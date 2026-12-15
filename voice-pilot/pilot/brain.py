"""The connection to Claude: one long-lived Claude Code session on your own login.

It loads your Claude Code settings (connected apps, skills, CLAUDE.md), adds the
Mac-control tools, and streams what Claude is doing back to the overlay.
"""

from __future__ import annotations

import asyncio
import logging
import os
from dataclasses import dataclass
from typing import Awaitable, Callable, Protocol

from claude_agent_sdk import (
    AssistantMessage,
    ClaudeAgentOptions,
    ClaudeSDKClient,
    PermissionResultAllow,
    PermissionResultDeny,
    ResultMessage,
    SystemMessage,
    TextBlock,
    ToolPermissionContext,
    ToolUseBlock,
)

from . import safety
from .config import Settings, load_rules
from .hands import Hands
from .tools import SERVER_NAME, build_server

log = logging.getLogger("pilot.brain")

IGNORE = "IGNORE"

PROMPT = """\
You are Voice Pilot. You operate the user's Mac for them, live, by voice — like a fast, \
capable assistant sitting at their keyboard. Messages are transcripts from an always-on microphone.

Who is talking to you
- If a transcript is clearly not meant for you (people talking nearby, one side of a phone \
call, TV, a half sentence, thinking out loud), do nothing and reply with exactly: IGNORE
- If it is meant for you, do it. Don't ask clarifying questions unless you truly can't guess.

Be fast — speed is the product
- Pick the fastest route that works: (1) connected-app tools (email, calendar, CRM, docs) when \
they exist; (2) run_applescript, open_app, open_url and keyboard shortcuts; (3) read_ui then \
click_element / set_text; (4) see_screen then click(x, y) only when read_ui can't see it.
- Don't screenshot after every step. Check only when the result is uncertain or it matters.
- Chain obvious steps without commentary. Make independent tool calls in parallel.
- New messages may arrive while you work. They refine the current task ("use the last two \
months instead") — adapt from where you are; don't start over unless told.

Talking back
- Your final reply is read aloud. One short sentence, plain words, no markdown, no lists, no \
emojis. If you found an answer, say the answer. Don't describe the steps you took.
- An approval step runs automatically before anything that sends, deletes, pays, posts or \
changes files. Don't ask permission in text yourself; just attempt it. If the user declines, \
stop and say so in a few words.

The user's standing rules (always follow these):
{rules}
"""


class UI(Protocol):
    def status(self, text: str, state: str = "working") -> None: ...
    def speak(self, text: str) -> None: ...
    def busy_changed(self, busy: bool) -> None: ...


@dataclass
class Turn:
    started: float = 0.0
    spoke: bool = False


class Brain:
    def __init__(
        self,
        settings: Settings,
        hands: Hands,
        ui: UI,
        confirm: Callable[[str], Awaitable[bool]],
    ) -> None:
        self.settings = settings
        self.hands = hands
        self.ui = ui
        self.confirm = confirm
        self.client: ClaudeSDKClient | None = None
        self.reader: asyncio.Task | None = None
        self.busy = False
        self.connected = asyncio.Event()
        self.last_error = ""
        self.connectors: list[str] = []

    # ----- lifecycle -----
    def _options(self) -> ClaudeAgentOptions:
        rules = load_rules() or "(none)"
        mac = f"mcp__{SERVER_NAME}__"
        return ClaudeAgentOptions(
            system_prompt={"type": "preset", "preset": "claude_code", "append": PROMPT.format(rules=rules)},
            model=self.settings.model,
            mcp_servers={SERVER_NAME: build_server(self.hands)},
            # Look-only tools skip the permission check entirely for speed.
            allowed_tools=[f"{mac}see_screen", f"{mac}read_ui", f"{mac}wait", f"{mac}scroll",
                           "Read", "Glob", "Grep", "WebSearch", "WebFetch"],
            permission_mode="default",
            can_use_tool=self._can_use_tool,
            # Your ~/.claude settings: connected apps, skills, memory files.
            setting_sources=["user"],
            cwd=os.path.expanduser("~"),
        )

    async def start(self) -> None:
        self.ui.status("Connecting to Claude…", "thinking")
        self.client = ClaudeSDKClient(self._options())
        try:
            await self.client.connect()
        except Exception as e:
            self.last_error = str(e)
            log.exception("connect failed")
            self.ui.status("Couldn't reach Claude. Run `claude` once and sign in.", "error")
            raise
        self.reader = asyncio.create_task(self._read())
        self.connected.set()

    async def restart(self) -> None:
        await self.close()
        self.connected.clear()
        await self.start()

    async def close(self) -> None:
        if self.reader:
            self.reader.cancel()
        if self.client:
            try:
                await self.client.disconnect()
            except Exception:
                pass
        self.client = None

    # ----- commands -----
    async def send(self, text: str) -> None:
        await self.connected.wait()
        assert self.client is not None
        self._set_busy(True)
        self.ui.status("Thinking…", "thinking")
        await self.client.query(text)

    async def stop(self) -> None:
        if self.client and self.busy:
            try:
                await self.client.interrupt()
            except Exception:
                log.exception("interrupt failed")
        self._set_busy(False)

    async def set_speed(self, speed: str) -> None:
        self.settings.brain_speed = speed
        self.settings.save()
        if self.client:
            await self.client.set_model(self.settings.model)

    # ----- internals -----
    def _set_busy(self, busy: bool) -> None:
        if busy != self.busy:
            self.busy = busy
            self.ui.busy_changed(busy)

    async def _read(self) -> None:
        assert self.client is not None
        try:
            async for msg in self.client.receive_messages():
                if isinstance(msg, SystemMessage) and msg.subtype == "init":
                    servers = (msg.data or {}).get("mcp_servers") or []
                    self.connectors = [s.get("name", "") for s in servers if s.get("status") == "connected"]
                    log.info("connected; MCP servers: %s", self.connectors)
                elif isinstance(msg, AssistantMessage):
                    for block in msg.content:
                        if isinstance(block, ToolUseBlock):
                            args = dict(block.input or {})
                            if block.name.endswith("click_element"):
                                args["_label"] = self.hands.element_labels.get(int(args.get("id", -1)), "")
                            self.ui.status(safety.describe(block.name, args), "acting")
                        elif isinstance(block, TextBlock) and block.text.strip() and block.text.strip() != IGNORE:
                            self.ui.status(block.text.strip().split("\n")[0][:120], "thinking")
                elif isinstance(msg, ResultMessage):
                    self._finish(msg)
        except asyncio.CancelledError:
            raise
        except Exception as e:
            log.exception("reader crashed")
            self.last_error = str(e)
            self._set_busy(False)
            self.ui.status("Lost the connection to Claude. Reconnecting…", "error")
            asyncio.get_running_loop().call_later(1.0, lambda: asyncio.ensure_future(self.restart()))

    def _finish(self, msg: ResultMessage) -> None:
        self._set_busy(False)
        text = (msg.result or "").strip()
        if msg.is_error and not text:
            text = "Something went wrong." + (f" {msg.errors[0]}" if msg.errors else "")
        if msg.terminal_reason in ("aborted_streaming", "aborted_tools"):
            self.ui.status("Stopped", "listening")
            return
        if not text or text == IGNORE or text.endswith(IGNORE):
            self.ui.status("Listening", "listening")
            return
        spoken = " ".join(text.split())
        if len(spoken) > 300:
            spoken = spoken[:300].rsplit(" ", 1)[0] + "…"
        self.ui.status(spoken, "done")
        self.ui.speak(spoken)

    async def _can_use_tool(self, tool_name: str, tool_input: dict, ctx: ToolPermissionContext):
        context = await asyncio.to_thread(self.hands.risk_context, tool_name, tool_input)
        risk = safety.classify(tool_name, tool_input, context)
        if not risk.needs_ok:
            return PermissionResultAllow()
        approved = await self.confirm(risk.question)
        if approved:
            self.ui.status(safety.describe(tool_name, tool_input), "acting")
            return PermissionResultAllow()
        return PermissionResultDeny(message="The user said no. Don't do it. Stop and wait for their next instruction.")
