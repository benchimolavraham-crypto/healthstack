"""Tier-one safety check: fast rules that decide which actions need a spoken "yes".

Everything Claude tries to do passes through classify() before it runs.
Reading, looking and navigating run straight away. Anything that sends,
deletes, pays, posts or changes files waits for the user's confirmation.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field

RISKY_LABEL = re.compile(
    r"\b(send|submit|delete|remove|trash|erase|discard|pay|purchase|buy|checkout|check out|"
    r"place order|order now|transfer|wire|post|publish|tweet|share|sign|e-?sign|"
    r"approve|accept|reply all|forward|unsubscribe|empty trash|cancel subscription|"
    r"close account|deactivate|uninstall|overwrite|replace all|archive all|mark all)\b",
    re.IGNORECASE,
)

# Buttons that back out of things are never risky, even inside a scary dialog.
SAFE_LABEL = re.compile(
    r"^\s*(cancel|close|no|not now|don'?t (send|delete|save)|keep|back|dismiss|later|skip|undo)\b",
    re.IGNORECASE,
)
# Fields where Return just searches or navigates.
HARMLESS_FIELD = re.compile(r"search|address|url|find|filter|go to|location|smart search", re.IGNORECASE)

MESSAGING_APPS = {
    "mail", "microsoft outlook", "outlook", "messages", "slack", "whatsapp", "telegram",
    "microsoft teams", "teams", "discord", "signal", "superhuman", "spark", "messenger",
}

READ_VERBS = (
    "search", "get", "list", "read", "query", "find", "lookup", "fetch", "check",
    "describe", "browse", "status", "preview", "render", "discover", "enrich",
    "research", "analysis", "download", "whoami", "ping", "context", "guide", "show",
)
SAFE_WRITE_VERBS = ("create_draft", "update_draft", "draft", "label", "create_label")
RISKY_VERBS = (
    "send", "delete", "trash", "forward", "reply", "remove", "publish", "post", "pay",
    "transfer", "spam", "respond", "vacation", "merge", "migration", "execute_sql",
    "deploy", "upload", "move", "rename", "batch", "filter", "share", "update",
    "manage", "create", "import", "write", "apply", "commit", "pause", "restore",
)

RISKY_SHELL = re.compile(
    r"(^|[;&|`(\s])(rm|rmdir|sudo|dd|mkfs|diskutil|shutdown|reboot|halt|kill|killall|pkill|"
    r"launchctl|chown|srm|shred|git\s+push|git\s+reset\s+--hard|git\s+clean|"
    r"defaults\s+write|crontab|security|networksetup|scutil|osascript|open\s+-a\s+mail)\b"
    r"|\bmv\s|>\s*[~/]|\|\s*(sh|bash|zsh)\b|curl[^|]*\|\s*|chmod\s+-R|\bsend\b",
    re.IGNORECASE,
)

ALWAYS_SAFE_TOOLS = {
    "Read", "Glob", "Grep", "WebSearch", "WebFetch", "TodoWrite", "Task", "Agent",
    "ToolSearch", "ListMcpResourcesTool", "ReadMcpResourceTool", "Skill",
    "mcp__mac__see_screen", "mcp__mac__read_ui", "mcp__mac__scroll", "mcp__mac__wait",
    "mcp__mac__open_app", "mcp__mac__open_url", "mcp__mac__drag",
    "mcp__mac__point_at", "mcp__mac__clear_marks",
    # do_steps checks each of its steps with classify() as it runs them.
    "mcp__mac__do_steps",
}


@dataclass
class Risk:
    needs_ok: bool
    question: str = ""  # spoken to the user, e.g. "Click Send in Outlook"


@dataclass
class Context:
    """What the Mac knows at the moment of the action (filled in by hands.py)."""

    frontmost_app: str = ""
    target_label: str = ""  # label of the button under the click, if known
    extra: dict = field(default_factory=dict)


def _short(s: str, n: int = 80) -> str:
    s = re.sub(r"\s+", " ", str(s)).strip()
    return s if len(s) <= n else s[: n - 1] + "…"


def _pretty_tool(name: str) -> tuple[str, str]:
    """mcp__claude_ai_Gmail__send_message -> ("Gmail", "send message")."""
    parts = name.split("__")
    if len(parts) >= 3:
        server = parts[1].replace("claude_ai_", "").replace("_", " ")
        return server, parts[-1].replace("_", " ")
    return "", name


def _connector_question(name: str, args: dict) -> str:
    server, action = _pretty_tool(name)
    bits = []
    for key in ("to", "recipient", "recipients", "email", "subject", "title", "name", "query", "path"):
        if key in args and args[key]:
            bits.append(f"{key} {_short(args[key], 50)}")
    detail = ", ".join(bits[:2])
    q = f"{server} wants to {action}" if server else f"Run {action}"
    return f"{q}: {detail}" if detail else q


def _return_submits(ctx: Context) -> bool:
    """Return in a single-line form field usually submits the form
    (Freefall safety/gate.py idea). Search and address bars are exempt."""
    role = ctx.extra.get("focused_role", "")
    if role not in ("AXTextField", "AXComboBox"):
        return False
    if ctx.extra.get("focused_subrole") == "AXSearchField":
        return False
    return not HARMLESS_FIELD.search(ctx.extra.get("focused_label", ""))


def classify(tool_name: str, args: dict, ctx: Context | None = None) -> Risk:
    ctx = ctx or Context()
    args = args or {}
    app = ctx.frontmost_app.lower()

    if tool_name in ALWAYS_SAFE_TOOLS:
        return Risk(False)

    # --- the Mac control tools -------------------------------------------
    if tool_name in ("mcp__mac__click", "mcp__mac__click_element"):
        label = ctx.target_label
        own = label.split(" — dialog says:")[0]
        if label and not SAFE_LABEL.search(own) and RISKY_LABEL.search(label):
            where = f" in {ctx.frontmost_app}" if ctx.frontmost_app else ""
            return Risk(True, f"Click {_short(own or label, 40)}{where}")
        return Risk(False)

    if tool_name == "mcp__mac__set_text":
        return Risk(False)

    if tool_name == "mcp__mac__type_text":
        text = str(args.get("text", ""))
        if "\n" in text.rstrip(" ") and app in MESSAGING_APPS:
            return Risk(True, f"Send a message in {ctx.frontmost_app}")
        if "\n" in text and _return_submits(ctx):
            return Risk(True, f"Type and press Return, which may submit a form in {ctx.frontmost_app or 'this app'}")
        return Risk(False)

    if tool_name == "mcp__mac__press_keys":
        keys = str(args.get("keys", "")).lower().replace(" ", "")
        if re.search(r"(cmd|command|ctrl|control)\+(shift\+)?(return|enter|d)\b", keys) and app in MESSAGING_APPS:
            return Risk(True, f"Send in {ctx.frontmost_app}")
        if re.search(r"(^|,)(return|enter)($|,)", keys) and app in MESSAGING_APPS:
            return Risk(True, f"Press Return to send in {ctx.frontmost_app}")
        if re.search(r"(^|,)(return|enter)($|,)", keys) and _return_submits(ctx):
            return Risk(True, f"Press Return, which may submit a form in {ctx.frontmost_app or 'this app'}")
        if re.search(r"(cmd|command)\+(shift\+)?(delete|backspace)", keys):
            return Risk(True, f"Delete with {keys} in {ctx.frontmost_app or 'this app'}")
        if re.search(r"(cmd|command)\+q\b", keys):
            return Risk(True, f"Quit {ctx.frontmost_app or 'the app'}")
        return Risk(False)

    if tool_name == "mcp__mac__run_applescript":
        script = str(args.get("script", ""))
        if re.search(r"\b(send|delete|remove|empty trash|shut down|restart|log out|do shell script)\b", script, re.I):
            return Risk(True, f"Run a script that does: {_short(script, 70)}")
        return Risk(False)

    if tool_name.startswith("mcp__mac__"):
        return Risk(False)

    # --- Claude Code built-ins ----------------------------------------------
    if tool_name == "Bash":
        cmd = str(args.get("command", ""))
        if RISKY_SHELL.search(cmd):
            return Risk(True, f"Run the command {_short(cmd, 70)}")
        return Risk(False)

    if tool_name in ("Write", "Edit", "MultiEdit", "NotebookEdit"):
        path = args.get("file_path") or args.get("notebook_path") or "a file"
        if tool_name == "Write" and not ctx.extra.get("file_exists", True):
            return Risk(False)
        return Risk(True, f"Change the file {_short(str(path), 60)}")

    # --- connectors (Gmail, Outlook, HubSpot, ...) -----------------------------
    if tool_name.startswith("mcp__"):
        action = tool_name.split("__")[-1].lower()
        if any(v in action for v in SAFE_WRITE_VERBS):
            return Risk(False)
        if any(action.startswith(v) or f"_{v}" in action for v in READ_VERBS) and not any(
            v in action for v in ("send", "delete", "trash")
        ):
            return Risk(False)
        if any(v in action for v in RISKY_VERBS):
            return Risk(True, _connector_question(tool_name, args))
        return Risk(True, _connector_question(tool_name, args))

    # Unknown tool: ask.
    return Risk(True, f"Use {tool_name}")


def describe(tool_name: str, args: dict) -> str:
    """Short on-screen caption for what Claude is doing right now."""
    a = args or {}
    simple = {
        "mcp__mac__see_screen": "Looking at the screen",
        "mcp__mac__read_ui": "Reading the screen",
        "mcp__mac__scroll": "Scrolling",
        "mcp__mac__drag": "Dragging",
        "mcp__mac__wait": "Waiting",
        "mcp__mac__set_text": "Filling in a field",
        "WebSearch": "Searching the web",
        "WebFetch": "Reading a web page",
        "Read": "Reading a file",
        "Glob": "Finding files",
        "Grep": "Searching files",
        "Bash": "Running a command",
        "Write": "Writing a file",
        "Edit": "Editing a file",
    }
    if tool_name == "mcp__mac__click_element":
        return f"Clicking {a.get('_label') or 'a button'}"
    if tool_name == "mcp__mac__do_steps":
        n = len(a.get("steps") or [])
        return f"Doing {n} step{'s' if n != 1 else ''}"
    if tool_name == "mcp__mac__point_at":
        return f"Pointing: {_short(a.get('text', ''), 50)}"
    if tool_name == "mcp__mac__click":
        return "Clicking"
    if tool_name == "mcp__mac__type_text":
        return f"Typing “{_short(a.get('text', ''), 40)}”"
    if tool_name == "mcp__mac__press_keys":
        return f"Pressing {a.get('keys', '')}"
    if tool_name == "mcp__mac__open_app":
        return f"Opening {a.get('name', '')}"
    if tool_name == "mcp__mac__open_url":
        return f"Opening {_short(a.get('url', ''), 50)}"
    if tool_name == "mcp__mac__run_applescript":
        return "Running a Mac script"
    if tool_name in simple:
        return simple[tool_name]
    server, action = _pretty_tool(tool_name)
    if server:
        return f"{server}: {action}"
    return tool_name
