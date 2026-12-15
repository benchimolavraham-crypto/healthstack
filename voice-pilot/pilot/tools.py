"""The Mac-control tools Claude can call, served in-process over MCP."""

from __future__ import annotations

import asyncio

from claude_agent_sdk import create_sdk_mcp_server, tool

from .hands import Hands

SERVER_NAME = "mac"


def _text(s: str) -> dict:
    return {"content": [{"type": "text", "text": s}]}


def _err(s: str) -> dict:
    return {"content": [{"type": "text", "text": s}], "is_error": True}


def build_server(hands: Hands):
    run = asyncio.to_thread

    @tool(
        "see_screen",
        "Screenshot of the main display. Slowest way to look; use read_ui first when the app is "
        "readable. Click coordinates are pixels in this image.",
        {"type": "object", "properties": {}},
    )
    async def see_screen(args):
        try:
            data, w, h = await run(hands.screenshot_b64)
            app = (await run(hands.frontmost))[0]
        except Exception as e:
            return _err(f"Screenshot failed: {e}. Check Screen Recording permission.")
        return {"content": [
            {"type": "image", "data": data, "mimeType": "image/jpeg"},
            {"type": "text", "text": f"Frontmost app: {app}. Image is {w}x{h} pixels."},
        ]}

    @tool(
        "read_ui",
        "Fast: lists the buttons, fields, links and text of an app's front window as text, each "
        "clickable item with an [id]. Defaults to the frontmost app.",
        {"type": "object", "properties": {
            "app": {"type": "string", "description": "App name, e.g. 'Microsoft Outlook'. Omit for frontmost."},
            "include_text": {"type": "boolean", "description": "Include static text (default true)."},
        }},
    )
    async def read_ui(args):
        try:
            return _text(await run(hands.read_ui, args.get("app"), 180, args.get("include_text", True)))
        except Exception as e:
            return _err(f"read_ui failed: {e}. Use see_screen.")

    @tool("click_element", "Press an item by its [id] from the latest read_ui.",
          {"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"]})
    async def click_element(args):
        return _text(await run(hands.click_element, int(args["id"])))

    @tool("set_text", "Replace the contents of a text field by its [id] from read_ui.",
          {"type": "object", "properties": {"id": {"type": "integer"}, "text": {"type": "string"}},
           "required": ["id", "text"]})
    async def set_text(args):
        return _text(await run(hands.set_text, int(args["id"]), str(args["text"])))

    @tool("click", "Click at (x, y) in see_screen pixels.",
          {"type": "object", "properties": {
              "x": {"type": "number"}, "y": {"type": "number"},
              "button": {"type": "string", "enum": ["left", "right"]},
              "count": {"type": "integer", "description": "2 for double-click"}},
           "required": ["x", "y"]})
    async def click(args):
        return _text(await run(hands.click, float(args["x"]), float(args["y"]),
                               args.get("button", "left"), int(args.get("count", 1))))

    @tool("drag", "Drag from (x1,y1) to (x2,y2) in see_screen pixels.",
          {"type": "object", "properties": {k: {"type": "number"} for k in ("x1", "y1", "x2", "y2")},
           "required": ["x1", "y1", "x2", "y2"]})
    async def drag(args):
        return _text(await run(hands.drag, args["x1"], args["y1"], args["x2"], args["y2"]))

    @tool("scroll", "Scroll at (x, y). down>0 scrolls down, right>0 scrolls right (in lines).",
          {"type": "object", "properties": {
              "x": {"type": "number"}, "y": {"type": "number"},
              "down": {"type": "integer"}, "right": {"type": "integer"}},
           "required": ["x", "y"]})
    async def scroll(args):
        return _text(await run(hands.scroll, args["x"], args["y"], int(args.get("down", 5)), int(args.get("right", 0))))

    @tool("type_text", "Type text into whatever has keyboard focus. '\\n' presses Return.",
          {"type": "object", "properties": {"text": {"type": "string"}}, "required": ["text"]})
    async def type_text(args):
        return _text(await run(hands.type_text, str(args["text"])))

    @tool("press_keys",
          "Press a key or shortcut, e.g. 'cmd+t', 'cmd+shift+4', 'return', 'escape', or a sequence "
          "separated by commas: 'cmd+a, delete'. Prefer shortcuts over clicking menus.",
          {"type": "object", "properties": {"keys": {"type": "string"}}, "required": ["keys"]})
    async def press_keys(args):
        return _text(await run(hands.press_keys, str(args["keys"])))

    @tool("open_app", "Open or switch to an app by name.",
          {"type": "object", "properties": {"name": {"type": "string"}}, "required": ["name"]})
    async def open_app(args):
        return _text(await run(hands.open_app, str(args["name"])))

    @tool("open_url", "Open a URL in the default browser.",
          {"type": "object", "properties": {"url": {"type": "string"}}, "required": ["url"]})
    async def open_url(args):
        return _text(await run(hands.open_url, str(args["url"])))

    @tool("run_applescript",
          "Run AppleScript. Fastest way to drive scriptable apps (Finder, Mail, Calendar, Notes, "
          "Safari, Chrome, Excel, Outlook, Music, System Events) without clicking.",
          {"type": "object", "properties": {"script": {"type": "string"}}, "required": ["script"]})
    async def run_applescript(args):
        return _text(await run(hands.run_applescript, str(args["script"])))

    @tool("wait", "Wait for something to load (max 10 seconds).",
          {"type": "object", "properties": {"seconds": {"type": "number"}}, "required": ["seconds"]})
    async def wait(args):
        await asyncio.sleep(max(0.0, min(10.0, float(args["seconds"]))))
        return _text("waited")

    tools = [see_screen, read_ui, click_element, set_text, click, drag, scroll, type_text,
             press_keys, open_app, open_url, run_applescript, wait]
    return create_sdk_mcp_server(name=SERVER_NAME, version="1.0.0", tools=tools)
