"""The Mac-control tools Claude can call, served in-process over MCP.

Every action goes through `gate` (the safety check, with a spoken yes/no when
needed) right before it runs, then waits for the screen to react and reports
"no visible change" when nothing happened. `do_steps` runs up to 8 actions
in one call, which is where most of the speed comes from (the multi-action
idea is from Freefall's brain/loop.py and Opensky's commands.js, both MIT).
"""

from __future__ import annotations

import asyncio
from typing import Awaitable, Callable

from claude_agent_sdk import create_sdk_mcp_server, tool

from .hands import Hands

SERVER_NAME = "mac"
P = f"mcp__{SERVER_NAME}__"

# gate(tool_name, args) -> None if allowed, else the reason it isn't.
Gate = Callable[[str, dict], Awaitable[str | None]]

NO_CHANGE = " — no visible change on screen. Check the target before retrying; don't repeat the same action."
FAILED_PREFIXES = ("No element", "Couldn't", "Unknown key", "AppleScript error", "stopped")


def _text(s: str) -> dict:
    return {"content": [{"type": "text", "text": s}]}


def _err(s: str) -> dict:
    return {"content": [{"type": "text", "text": s}], "is_error": True}


def _failed(result: str) -> bool:
    return result.startswith(FAILED_PREFIXES) or " is gone" in result or "changed. Call" in result or "moved. Call" in result


def build_server(hands: Hands, gate: Gate):
    run = asyncio.to_thread

    async def act(name: str, args: dict, fn: Callable[[], str], expect_change: bool = True) -> str:
        """Gate, run, then wait for the screen to react."""
        denied = await gate(P + name, args)
        if denied:
            return "NOT DONE: " + denied
        before = await run(hands.frame_fp) if (expect_change and hands.screen.fast) else None
        result = await run(fn)
        if expect_change and before is not None and not _failed(result):
            if not await run(hands.settle, before):
                result += NO_CHANGE
        return result

    async def look_result(note: str, with_table: bool = True) -> dict:
        content = []
        try:
            data, w, h = await run(hands.screenshot, False)
            if data:
                content.append({"type": "image", "data": data, "mimeType": "image/jpeg"})
                note += f"\nScreenshot attached ({w}x{h} px; click coordinates are in these pixels)."
            else:
                note += "\nScreen looks the same as your last screenshot."
        except Exception as e:
            note += f"\n(Screenshot failed: {e})"
        if with_table:
            try:
                note += "\n\n" + await run(hands.read_ui, None, 90, True, 0.5)
            except Exception:
                pass
        content.append({"type": "text", "text": note})
        return {"content": content}

    # ------------------------------------------------------------------ looking
    @tool("see_screen",
          "Screenshot of the main display, plus the front window's clickable items. Only call it when the "
          "screen info attached to the user's message is out of date. Coordinates are pixels in the image.",
          {"type": "object", "properties": {
              "force": {"type": "boolean", "description": "Send the image even if nothing changed."}}})
    async def see_screen(args):
        content = []
        try:
            data, w, h = await run(hands.screenshot, bool(args.get("force", False)))
            app = (await run(hands.frontmost))[0]
        except Exception as e:
            return _err(f"Screenshot failed: {e}. Check Screen Recording permission.")
        if data:
            content.append({"type": "image", "data": data, "mimeType": "image/jpeg"})
            content.append({"type": "text", "text": f"Frontmost app: {app}. Image is {w}x{h} pixels."})
        else:
            content.append({"type": "text", "text": f"Frontmost app: {app}. Screen unchanged since your last screenshot."})
        return {"content": content}

    @tool("read_ui",
          "Fast: the front window's buttons, fields, links and text as a numbered list. Open dialogs and menus "
          "are listed first. Use the [id]s with click_element, set_text and do_steps.",
          {"type": "object", "properties": {
              "app": {"type": "string", "description": "App name. Omit for the frontmost app."},
              "include_text": {"type": "boolean", "description": "Include static text (default true)."}}})
    async def read_ui(args):
        try:
            return _text(await run(hands.read_ui, args.get("app"), 150, args.get("include_text", True), 0.8))
        except Exception as e:
            return _err(f"read_ui failed: {e}. Use see_screen.")

    # ------------------------------------------------------------------ batch
    @tool("do_steps",
          "FASTEST way to act: run up to 8 actions in order in one call, e.g. click a field, type, press a "
          "shortcut. Stops at the first step that fails or has no visible effect. Returns a fresh screenshot "
          "and item list at the end. Actions: click_element{id}, set_text{id,text}, click{x,y,button?,count?}, "
          "type{text}, keys{keys}, scroll{down,x?,y?}, open_app{name}, open_url{url}, wait{seconds}.",
          {"type": "object", "properties": {
              "steps": {"type": "array", "maxItems": 8, "items": {"type": "object", "properties": {
                  "action": {"type": "string", "enum": ["click_element", "set_text", "click", "type", "keys",
                                                        "scroll", "open_app", "open_url", "wait"]},
                  "id": {"type": "integer"}, "x": {"type": "number"}, "y": {"type": "number"},
                  "text": {"type": "string"}, "keys": {"type": "string"}, "down": {"type": "integer"},
                  "button": {"type": "string", "enum": ["left", "right"]}, "count": {"type": "integer"},
                  "name": {"type": "string"}, "url": {"type": "string"}, "seconds": {"type": "number"}},
                  "required": ["action"]}},
              "look_after": {"type": "boolean", "description": "Return a screenshot at the end (default true)."}},
           "required": ["steps"]})
    async def do_steps(args):
        steps = list(args.get("steps") or [])[:8]
        log: list[str] = []
        for i, s in enumerate(steps, 1):
            if hands.cancelled.is_set():
                log.append(f"{i}. stopped: the user took over")
                break
            a = s.get("action", "")
            try:
                if a == "click_element":
                    r = await act("click_element", {"id": s["id"]}, lambda s=s: hands.click_element(int(s["id"])))
                elif a == "set_text":
                    r = await act("set_text", s, lambda s=s: hands.set_text(int(s["id"]), str(s["text"])), False)
                elif a == "click":
                    r = await act("click", s, lambda s=s: hands.click(float(s["x"]), float(s["y"]),
                                                                       s.get("button", "left"), int(s.get("count", 1))))
                elif a == "type":
                    r = await act("type_text", {"text": s["text"]},
                                  lambda s=s: hands.type_text(str(s["text"]), hands.cancelled.is_set), False)
                elif a == "keys":
                    r = await act("press_keys", {"keys": s["keys"]}, lambda s=s: hands.press_keys(str(s["keys"])))
                elif a == "scroll":
                    r = await act("scroll", s, lambda s=s: hands.scroll(s.get("x"), s.get("y"), int(s.get("down", 5))), False)
                elif a == "open_app":
                    r = await act("open_app", s, lambda s=s: hands.open_app(str(s["name"])))
                elif a == "open_url":
                    r = await act("open_url", s, lambda s=s: hands.open_url(str(s["url"])))
                elif a == "wait":
                    await asyncio.sleep(max(0.0, min(5.0, float(s.get("seconds", 1)))))
                    r = "waited"
                else:
                    r = f"Couldn't: unknown action {a!r}"
            except KeyError as e:
                r = f"Couldn't: step is missing {e}"
            log.append(f"{i}. {r}")
            if r.startswith("NOT DONE") or _failed(r) or r.endswith(NO_CHANGE.strip()) or NO_CHANGE in r:
                if i < len(steps):
                    log.append(f"Stopped before step {i + 1}.")
                break
        summary = "\n".join(log)
        if args.get("look_after", True):
            return await look_result(summary)
        return _text(summary)

    # ------------------------------------------------------------------ single actions
    @tool("click_element", "Press an item by its [id] from the latest item list.",
          {"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"]})
    async def click_element(args):
        return _text(await act("click_element", args, lambda: hands.click_element(int(args["id"]))))

    @tool("set_text", "Replace the contents of a text field by its [id].",
          {"type": "object", "properties": {"id": {"type": "integer"}, "text": {"type": "string"}},
           "required": ["id", "text"]})
    async def set_text(args):
        return _text(await act("set_text", args, lambda: hands.set_text(int(args["id"]), str(args["text"])), False))

    @tool("click", "Click at (x, y) in screenshot pixels. Prefer click_element when the item has an [id].",
          {"type": "object", "properties": {
              "x": {"type": "number"}, "y": {"type": "number"},
              "button": {"type": "string", "enum": ["left", "right"]},
              "count": {"type": "integer", "description": "2 for double-click"}},
           "required": ["x", "y"]})
    async def click(args):
        return _text(await act("click", args, lambda: hands.click(
            float(args["x"]), float(args["y"]), args.get("button", "left"), int(args.get("count", 1)))))

    @tool("drag", "Drag from (x1,y1) to (x2,y2) in screenshot pixels.",
          {"type": "object", "properties": {k: {"type": "number"} for k in ("x1", "y1", "x2", "y2")},
           "required": ["x1", "y1", "x2", "y2"]})
    async def drag(args):
        return _text(await act("drag", args, lambda: hands.drag(args["x1"], args["y1"], args["x2"], args["y2"])))

    @tool("scroll", "Scroll. down>0 scrolls down (lines); optional x,y moves the pointer there first.",
          {"type": "object", "properties": {
              "x": {"type": "number"}, "y": {"type": "number"},
              "down": {"type": "integer"}, "right": {"type": "integer"}}})
    async def scroll(args):
        return _text(await act("scroll", args, lambda: hands.scroll(
            args.get("x"), args.get("y"), int(args.get("down", 5)), int(args.get("right", 0)))))

    @tool("type_text", "Type text into whatever has keyboard focus. '\\n' presses Return.",
          {"type": "object", "properties": {"text": {"type": "string"}}, "required": ["text"]})
    async def type_text(args):
        return _text(await act("type_text", args, lambda: hands.type_text(str(args["text"]), hands.cancelled.is_set), False))

    @tool("press_keys",
          "Press a key or shortcut: 'cmd+t', 'cmd+shift+4', 'return', 'escape', or a comma sequence "
          "'cmd+a, delete'. Shortcuts beat clicking through menus.",
          {"type": "object", "properties": {"keys": {"type": "string"}}, "required": ["keys"]})
    async def press_keys(args):
        return _text(await act("press_keys", args, lambda: hands.press_keys(str(args["keys"]))))

    @tool("open_app", "Open or switch to an app by name.",
          {"type": "object", "properties": {"name": {"type": "string"}}, "required": ["name"]})
    async def open_app(args):
        return _text(await act("open_app", args, lambda: hands.open_app(str(args["name"]))))

    @tool("open_url", "Open a URL in the default browser.",
          {"type": "object", "properties": {"url": {"type": "string"}}, "required": ["url"]})
    async def open_url(args):
        return _text(await act("open_url", args, lambda: hands.open_url(str(args["url"]))))

    @tool("run_applescript",
          "Run AppleScript. Fastest way to drive scriptable apps (Finder, Mail, Calendar, Notes, Safari, "
          "Chrome, Excel, Outlook, Music, System Events) without clicking.",
          {"type": "object", "properties": {"script": {"type": "string"}}, "required": ["script"]})
    async def run_applescript(args):
        return _text(await act("run_applescript", args, lambda: hands.run_applescript(str(args["script"])), False))

    @tool("wait", "Wait for something to load (max 10 seconds).",
          {"type": "object", "properties": {"seconds": {"type": "number"}}, "required": ["seconds"]})
    async def wait(args):
        await asyncio.sleep(max(0.0, min(10.0, float(args["seconds"]))))
        return _text("waited")

    # ------------------------------------------------------------------ showing, not doing
    @tool("point_at",
          "Draw an arrow with a short label on the user's screen at (x, y) screenshot pixels, without "
          "clicking. Use it when the user asks where something is or how to do something themselves.",
          {"type": "object", "properties": {
              "x": {"type": "number"}, "y": {"type": "number"},
              "text": {"type": "string", "description": "A few words, e.g. 'Click Share here'"}},
           "required": ["x", "y", "text"]})
    async def point_at(args):
        if hands.on_mark:
            x, y = hands.to_points(float(args["x"]), float(args["y"]))
            hands.on_mark("point", x, y, str(args["text"])[:80])
        return _text("pointed (stays on screen for 8 seconds)")

    @tool("clear_marks", "Remove arrows drawn with point_at.", {"type": "object", "properties": {}})
    async def clear_marks(args):
        if hands.on_mark:
            hands.on_mark("clear", 0, 0, "")
        return _text("cleared")

    tools = [see_screen, read_ui, do_steps, click_element, set_text, click, drag, scroll, type_text,
             press_keys, open_app, open_url, run_applescript, wait, point_at, clear_marks]
    return create_sdk_mcp_server(name=SERVER_NAME, version="1.1.0", tools=tools)
