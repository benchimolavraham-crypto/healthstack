"""Controls the Mac: screenshots, reading apps as text, mouse and keyboard.

Coordinates given to and from Claude are in *screenshot pixels* (the image
see_screen returns). They are converted to macOS points here.
"""

from __future__ import annotations

import base64
import io
import math
import os
import re
import subprocess
import tempfile
import threading
import time
from collections import deque
from pathlib import Path
from typing import Callable

import ApplicationServices as AX
import Quartz
from AppKit import NSWorkspace
from PIL import Image

from .config import Settings
from .safety import Context

INTERACTIVE_ROLES = {
    "AXButton", "AXTextField", "AXTextArea", "AXCheckBox", "AXRadioButton",
    "AXPopUpButton", "AXMenuButton", "AXComboBox", "AXLink", "AXTab", "AXMenuItem",
    "AXSlider", "AXSearchField", "AXSecureTextField", "AXDisclosureTriangle",
    "AXCell", "AXRow", "AXIncrementor", "AXSwitch", "AXToggle",
}
TEXT_ROLES = {"AXStaticText", "AXHeading", "AXImage"}
ROLE_NAMES = {
    "AXButton": "button", "AXTextField": "text field", "AXTextArea": "text area",
    "AXCheckBox": "checkbox", "AXRadioButton": "radio", "AXPopUpButton": "popup",
    "AXMenuButton": "menu button", "AXComboBox": "combo box", "AXLink": "link",
    "AXTab": "tab", "AXMenuItem": "menu item", "AXSlider": "slider",
    "AXSearchField": "search field", "AXSecureTextField": "password field",
    "AXCell": "cell", "AXRow": "row", "AXStaticText": "text", "AXHeading": "heading",
    "AXImage": "image", "AXSwitch": "switch", "AXDisclosureTriangle": "disclosure",
}

KEY_CODES = {
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
    "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
    "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
    "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36,
    "enter": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43,
    "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
    "delete": 51, "backspace": 51, "escape": 53, "esc": 53,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
    "f9": 101, "f10": 109, "f11": 103, "f12": 111, "home": 115, "pageup": 116,
    "forwarddelete": 117, "end": 119, "pagedown": 121, "left": 123, "right": 124,
    "down": 125, "up": 126,
}
MODIFIERS = {
    "cmd": Quartz.kCGEventFlagMaskCommand, "command": Quartz.kCGEventFlagMaskCommand,
    "shift": Quartz.kCGEventFlagMaskShift,
    "alt": Quartz.kCGEventFlagMaskAlternate, "option": Quartz.kCGEventFlagMaskAlternate,
    "opt": Quartz.kCGEventFlagMaskAlternate,
    "ctrl": Quartz.kCGEventFlagMaskControl, "control": Quartz.kCGEventFlagMaskControl,
    "fn": Quartz.kCGEventFlagMaskSecondaryFn,
}


def _ax(el, attr):
    try:
        err, val = AX.AXUIElementCopyAttributeValue(el, attr, None)
    except Exception:
        return None
    return val if err == 0 else None


def _point(v):
    try:
        ok, p = AX.AXValueGetValue(v, AX.kAXValueCGPointType, None)
        return (p.x, p.y) if ok else None
    except Exception:
        return None


def _size(v):
    try:
        ok, s = AX.AXValueGetValue(v, AX.kAXValueCGSizeType, None)
        return (s.width, s.height) if ok else None
    except Exception:
        return None


def _text(v, limit=100) -> str:
    if v is None:
        return ""
    s = str(v)
    if s.startswith("<") and "AXValue" in s:
        return ""
    s = re.sub(r"\s+", " ", s).strip()
    return s if len(s) <= limit else s[: limit - 1] + "…"


def _label(el) -> str:
    for attr in ("AXTitle", "AXDescription", "AXValue", "AXPlaceholderValue", "AXHelp"):
        t = _text(_ax(el, attr))
        if t:
            return t
    title_el = _ax(el, "AXTitleUIElement")
    if title_el is not None:
        return _text(_ax(title_el, "AXValue")) or _text(_ax(title_el, "AXTitle"))
    return ""


class Hands:
    def __init__(self, settings: Settings, on_action: Callable[[str, float, float], None] | None = None):
        self.settings = settings
        self.on_action = on_action  # overlay ring: (kind, x_points, y_points)
        self.elements: dict[int, object] = {}
        self.element_labels: dict[int, str] = {}
        self.lock = threading.Lock()
        self.expected_pos: tuple[float, float] | None = None
        self.last_synthetic = 0.0  # time of our last mouse/key event
        self.system = AX.AXUIElementCreateSystemWide()
        b = Quartz.CGDisplayBounds(Quartz.CGMainDisplayID())
        self.screen_w, self.screen_h = b.size.width, b.size.height
        self.img_w = min(settings.max_screenshot_width, int(self.screen_w))
        self.scale = self.screen_w / self.img_w  # screenshot px -> points

    # ---------- permissions ----------
    @staticmethod
    def check_permissions(prompt: bool = True) -> dict[str, bool]:
        trusted = bool(AX.AXIsProcessTrustedWithOptions({AX.kAXTrustedCheckOptionPrompt: prompt}))
        screen = True
        pre = getattr(Quartz, "CGPreflightScreenCaptureAccess", None)
        if pre is not None:
            screen = bool(pre())
            if not screen and prompt:
                req = getattr(Quartz, "CGRequestScreenCaptureAccess", None)
                if req:
                    req()
        return {"accessibility": trusted, "screen_recording": screen}

    # ---------- coordinates ----------
    def to_points(self, x: float, y: float) -> tuple[float, float]:
        return (max(0, min(self.screen_w - 1, x * self.scale)), max(0, min(self.screen_h - 1, y * self.scale)))

    def to_pixels(self, x: float, y: float) -> tuple[int, int]:
        return (round(x / self.scale), round(y / self.scale))

    def mouse_pos(self) -> tuple[float, float]:
        p = Quartz.CGEventGetLocation(Quartz.CGEventCreate(None))
        return (p.x, p.y)

    # ---------- looking ----------
    def frontmost(self) -> tuple[str, int]:
        app = NSWorkspace.sharedWorkspace().frontmostApplication()
        return (str(app.localizedName()), int(app.processIdentifier()))

    def screenshot_b64(self) -> tuple[str, int, int]:
        fd, path = tempfile.mkstemp(suffix=".png")
        os.close(fd)
        try:
            subprocess.run(["screencapture", "-x", "-m", "-t", "png", path], check=True, timeout=10)
            img = Image.open(path).convert("RGB")
        finally:
            try:
                os.unlink(path)
            except OSError:
                pass
        h = round(img.height * self.img_w / img.width)
        img = img.resize((self.img_w, h), Image.LANCZOS)
        buf = io.BytesIO()
        img.save(buf, format="JPEG", quality=72)
        return base64.b64encode(buf.getvalue()).decode(), self.img_w, h

    def _app_element(self, app_name: str | None):
        if app_name:
            for ra in NSWorkspace.sharedWorkspace().runningApplications():
                if ra.localizedName() and str(ra.localizedName()).lower() == app_name.lower():
                    return AX.AXUIElementCreateApplication(ra.processIdentifier()), str(ra.localizedName())
        name, pid = self.frontmost()
        return AX.AXUIElementCreateApplication(pid), name

    def read_ui(self, app_name: str | None = None, max_items: int = 180, include_text: bool = True) -> str:
        app, name = self._app_element(app_name)
        # Chrome and Electron apps only expose their contents when asked.
        try:
            AX.AXUIElementSetAttributeValue(app, "AXManualAccessibility", True)
            AX.AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface", True)
        except Exception:
            pass
        win = _ax(app, "AXFocusedWindow")
        if win is None:
            wins = _ax(app, "AXWindows") or []
            win = wins[0] if wins else None
        if win is None:
            return f"{name}: no window found. Try see_screen."
        title = _text(_ax(win, "AXTitle"), 80)

        with self.lock:
            self.elements.clear()
            self.element_labels.clear()
        lines: list[str] = []
        queue = deque([(win, 0)])
        visited = 0
        seen_text: set[str] = set()
        while queue and visited < 4000 and len(lines) < max_items:
            el, depth = queue.popleft()
            visited += 1
            role = str(_ax(el, "AXRole") or "")
            interesting = role in INTERACTIVE_ROLES or (include_text and role in TEXT_ROLES)
            if interesting:
                pos, size = _point(_ax(el, "AXPosition")), _size(_ax(el, "AXSize"))
                if pos and size and size[0] > 1 and size[1] > 1:
                    cx, cy = pos[0] + size[0] / 2, pos[1] + size[1] / 2
                    if 0 <= cx <= self.screen_w and 0 <= cy <= self.screen_h:
                        label = _label(el)
                        if role in TEXT_ROLES:
                            if label and label not in seen_text:
                                seen_text.add(label)
                                px, py = self.to_pixels(cx, cy)
                                lines.append(f'   {ROLE_NAMES.get(role, role)} "{label}" ({px},{py})')
                        elif label or role in ("AXTextField", "AXTextArea", "AXSearchField"):
                            with self.lock:
                                eid = len(self.elements) + 1
                                self.elements[eid] = el
                                self.element_labels[eid] = label
                            px, py = self.to_pixels(cx, cy)
                            extra = ""
                            if _ax(el, "AXEnabled") is False:
                                extra += " disabled"
                            if _ax(el, "AXFocused"):
                                extra += " focused"
                            lines.append(f'[{eid}] {ROLE_NAMES.get(role, role)} "{label}" ({px},{py}){extra}')
            if depth < 40:
                for child in _ax(el, "AXChildren") or []:
                    queue.append((child, depth + 1))
        header = f'{name} — window "{title}". [id] items can be clicked with click_element; (x,y) are screenshot pixels.'
        if not lines:
            return header + "\nNothing readable here (the app may draw its own UI). Use see_screen."
        more = "\n(list cut off; scroll or use see_screen for the rest)" if len(lines) >= max_items else ""
        return header + "\n" + "\n".join(lines) + more

    def label_at(self, x_px: float, y_px: float) -> str:
        x, y = self.to_points(x_px, y_px)
        try:
            err, el = AX.AXUIElementCopyElementAtPosition(self.system, x, y, None)
        except Exception:
            return ""
        if err != 0 or el is None:
            return ""
        label = _label(el)
        if not label:
            parent = _ax(el, "AXParent")
            if parent is not None:
                label = _label(parent)
        return label

    def risk_context(self, tool_name: str, args: dict) -> Context:
        ctx = Context()
        try:
            ctx.frontmost_app = self.frontmost()[0]
        except Exception:
            pass
        try:
            if tool_name == "mcp__mac__click_element":
                ctx.target_label = self.element_labels.get(int(args.get("id", -1)), "")
            elif tool_name == "mcp__mac__click":
                ctx.target_label = self.label_at(float(args.get("x", 0)), float(args.get("y", 0)))
            elif tool_name == "Write":
                p = str(args.get("file_path", ""))
                ctx.extra["file_exists"] = bool(p) and Path(os.path.expanduser(p)).exists()
        except Exception:
            pass
        return ctx

    # ---------- mouse ----------
    def _post(self, ev) -> None:
        self.last_synthetic = time.time()
        Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)

    def _move_points(self, x: float, y: float) -> None:
        speed = self.settings.action_speed
        if speed != "fast":
            sx, sy = self.mouse_pos()
            dist = math.hypot(x - sx, y - sy)
            seconds = (0.45 if speed == "deliberate" else 0.18) * min(1.0, dist / 800 + 0.3)
            steps = max(2, int(seconds / 0.012))
            for i in range(1, steps):
                t = i / steps
                t = t * t * (3 - 2 * t)  # ease in-out
                self._post(Quartz.CGEventCreateMouseEvent(
                    None, Quartz.kCGEventMouseMoved, (sx + (x - sx) * t, sy + (y - sy) * t), Quartz.kCGMouseButtonLeft))
                self.expected_pos = (sx + (x - sx) * t, sy + (y - sy) * t)
                time.sleep(seconds / steps)
        self._post(Quartz.CGEventCreateMouseEvent(None, Quartz.kCGEventMouseMoved, (x, y), Quartz.kCGMouseButtonLeft))
        self.expected_pos = (x, y)

    def click(self, x_px: float, y_px: float, button: str = "left", count: int = 1) -> str:
        x, y = self.to_points(x_px, y_px)
        self._move_points(x, y)
        if self.on_action:
            self.on_action("click", x, y)
        if button == "right":
            down, up, btn = Quartz.kCGEventRightMouseDown, Quartz.kCGEventRightMouseUp, Quartz.kCGMouseButtonRight
        else:
            down, up, btn = Quartz.kCGEventLeftMouseDown, Quartz.kCGEventLeftMouseUp, Quartz.kCGMouseButtonLeft
        for i in range(1, max(1, min(3, count)) + 1):
            for etype in (down, up):
                ev = Quartz.CGEventCreateMouseEvent(None, etype, (x, y), btn)
                Quartz.CGEventSetIntegerValueField(ev, Quartz.kCGMouseEventClickState, i)
                self._post(ev)
            time.sleep(0.02)
        return f"{button} click x{count} at ({round(x_px)},{round(y_px)})"

    def drag(self, x1: float, y1: float, x2: float, y2: float) -> str:
        a, b = self.to_points(x1, y1), self.to_points(x2, y2)
        self._move_points(*a)
        self._post(Quartz.CGEventCreateMouseEvent(None, Quartz.kCGEventLeftMouseDown, a, Quartz.kCGMouseButtonLeft))
        steps = 20
        for i in range(1, steps + 1):
            p = (a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps)
            self._post(Quartz.CGEventCreateMouseEvent(None, Quartz.kCGEventLeftMouseDragged, p, Quartz.kCGMouseButtonLeft))
            self.expected_pos = p
            time.sleep(0.01)
        self._post(Quartz.CGEventCreateMouseEvent(None, Quartz.kCGEventLeftMouseUp, b, Quartz.kCGMouseButtonLeft))
        return "dragged"

    def scroll(self, x_px: float, y_px: float, down: int = 5, right: int = 0) -> str:
        self._move_points(*self.to_points(x_px, y_px))
        ev = Quartz.CGEventCreateScrollWheelEvent(None, Quartz.kCGScrollEventUnitLine, 2, -int(down), -int(right))
        self._post(ev)
        return "scrolled"

    # ---------- accessibility actions ----------
    def click_element(self, eid: int) -> str:
        with self.lock:
            el = self.elements.get(eid)
            label = self.element_labels.get(eid, "")
        if el is None:
            return f"No element [{eid}]. Call read_ui again; ids change every time."
        pos, size = _point(_ax(el, "AXPosition")), _size(_ax(el, "AXSize"))
        if pos and size and self.on_action:
            self.on_action("click", pos[0] + size[0] / 2, pos[1] + size[1] / 2)
        try:
            err = AX.AXUIElementPerformAction(el, "AXPress")
        except Exception:
            err = -1
        if err == 0:
            self.last_synthetic = time.time()
            return f'pressed [{eid}] "{label}"'
        if pos and size:
            cx, cy = self.to_pixels(pos[0] + size[0] / 2, pos[1] + size[1] / 2)
            self.click(cx, cy)
            return f'clicked [{eid}] "{label}"'
        return f"Couldn't press [{eid}]; try click(x,y) from see_screen."

    def set_text(self, eid: int, text: str) -> str:
        with self.lock:
            el = self.elements.get(eid)
        if el is None:
            return f"No element [{eid}]. Call read_ui again."
        try:
            AX.AXUIElementSetAttributeValue(el, "AXFocused", True)
            err = AX.AXUIElementSetAttributeValue(el, "AXValue", text)
        except Exception:
            err = -1
        if err == 0 and _text(_ax(el, "AXValue"), 10_000) == re.sub(r"\s+", " ", text).strip():
            return f"set [{eid}]"
        # Fall back to clicking the field and typing.
        pos, size = _point(_ax(el, "AXPosition")), _size(_ax(el, "AXSize"))
        if pos and size:
            cx, cy = self.to_pixels(pos[0] + size[0] / 2, pos[1] + size[1] / 2)
            self.click(cx, cy)
        self.press_keys("cmd+a")
        self.type_text(text)
        return f"typed into [{eid}]"

    # ---------- keyboard ----------
    def type_text(self, text: str) -> str:
        parts = text.split("\n")
        for i, part in enumerate(parts):
            for j in range(0, len(part), 16):
                chunk = part[j : j + 16]
                n = len(chunk.encode("utf-16-le")) // 2
                for is_down in (True, False):
                    ev = Quartz.CGEventCreateKeyboardEvent(None, 0, is_down)
                    Quartz.CGEventKeyboardSetUnicodeString(ev, n, chunk)
                    self._post(ev)
                time.sleep(0.004)
            if i < len(parts) - 1:
                self._key(KEY_CODES["return"], 0)
        return f"typed {len(text)} characters"

    def _key(self, code: int, flags: int) -> None:
        for is_down in (True, False):
            ev = Quartz.CGEventCreateKeyboardEvent(None, code, is_down)
            Quartz.CGEventSetFlags(ev, flags)
            self._post(ev)
        time.sleep(0.01)

    def press_keys(self, keys: str) -> str:
        """'cmd+shift+t', 'return', or a sequence: 'cmd+a, delete'."""
        done = []
        for combo in [c.strip() for c in keys.split(",") if c.strip()]:
            parts = [p.strip().lower() for p in combo.replace(" ", "").split("+") if p.strip()]
            flags = 0
            key = None
            for p in parts:
                if p in MODIFIERS:
                    flags |= MODIFIERS[p]
                else:
                    key = p
            if key is None or key not in KEY_CODES:
                return f"Unknown key in '{combo}'. Known: letters, digits, return, tab, space, escape, delete, arrows, f1-f12."
            self._key(KEY_CODES[key], flags)
            done.append(combo)
        return "pressed " + ", ".join(done)

    # ---------- apps ----------
    @staticmethod
    def find_app(name: str) -> str | None:
        """Return the real app name if an app matching `name` is installed."""
        want = re.sub(r"[^a-z0-9]", "", name.lower())
        if not want:
            return None
        roots = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                 os.path.expanduser("~/Applications"), "/Applications/Utilities"]
        candidates = []
        for root in roots:
            try:
                for entry in os.listdir(root):
                    if entry.endswith(".app"):
                        candidates.append(entry[:-4])
            except OSError:
                continue
        norm = {c: re.sub(r"[^a-z0-9]", "", c.lower()) for c in candidates}
        for c, n in norm.items():
            if n == want:
                return c
        for c, n in norm.items():
            if n.startswith(want) or n.endswith(want) or (len(want) >= 4 and want in n):
                return c
        return None

    def open_app(self, name: str) -> str:
        real = self.find_app(name) or name
        r = subprocess.run(["open", "-a", real], capture_output=True, text=True, timeout=15)
        if r.returncode != 0:
            return f"Couldn't open {name}: {r.stderr.strip()[:200]}"
        return f"opened {real}"

    def open_url(self, url: str) -> str:
        if not re.match(r"^[a-z][a-z0-9+.-]*:", url):
            url = "https://" + url
        r = subprocess.run(["open", url], capture_output=True, text=True, timeout=15)
        return "opened " + url if r.returncode == 0 else f"Couldn't open {url}: {r.stderr.strip()[:200]}"

    def run_applescript(self, script: str) -> str:
        try:
            r = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=45)
        except subprocess.TimeoutExpired:
            return "AppleScript timed out after 45 seconds."
        out = (r.stdout or "").strip()
        if r.returncode != 0:
            return f"AppleScript error: {(r.stderr or '').strip()[:500]}"
        return out[:4000] if out else "done"
