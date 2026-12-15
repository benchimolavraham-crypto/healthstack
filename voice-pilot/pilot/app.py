"""The menu-bar app: ties ears, brain, hands, mouth and overlay together.

Click the ✈︎ in the menu bar (or press Option-Space) to start. While it's on,
Pilot listens all the time. Press Escape twice, say "stop", or grab the mouse
to stop whatever it's doing.
"""

from __future__ import annotations

import asyncio
import logging
import math
import subprocess
import threading
import time

import rumps
from AppKit import NSEvent
from PyObjCTools import AppHelper

from . import router
from .brain import Brain
from .config import ACTION_SPEEDS, BRAIN_MODELS, LOG_FILE, RULES_FILE, Settings
from .ears import Ears
from .hands import Hands
from .mouth import Mouth
from .overlay import Overlay

log = logging.getLogger("pilot.app")

KEY_DOWN_MASK = 1 << 10
SHIFT, CTRL, OPTION, CMD = 1 << 17, 1 << 18, 1 << 19, 1 << 20
ESC, SPACE = 53, 49
TAKEOVER_PX = 60


def notify(title: str, message: str) -> None:
    """macOS notification that works without an app bundle."""
    script = f'display notification {_q(message)} with title {_q(title)}'
    subprocess.Popen(["osascript", "-e", script], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def _q(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


class PilotApp(rumps.App):
    def __init__(self) -> None:
        super().__init__("Voice Pilot", title="✈︎", quit_button=None)
        self.settings = Settings.load()
        self.overlay = Overlay()
        self.mouth = Mouth(self.settings)
        self.hands = Hands(self.settings, on_action=lambda kind, x, y: self.overlay.ring_at(x, y))
        self.ears = Ears(self.settings, self._on_text, self._on_speech)
        self.loop = asyncio.new_event_loop()
        threading.Thread(target=self.loop.run_forever, daemon=True, name="asyncio").start()
        self.brain = Brain(self.settings, self.hands, self, self._confirm)

        self.session = False
        self.ears_ready = False
        self.brain_ready = False
        self.pending: asyncio.Future | None = None
        self.last_exchange = 0.0
        self.last_esc = 0.0

        self._build_menu()
        self._key_monitor = NSEvent.addGlobalMonitorForEventsMatchingMask_handler_(KEY_DOWN_MASK, self._on_key)
        threading.Thread(target=self._watch_mouse, daemon=True, name="mouse-watch").start()
        threading.Thread(target=self._warm_up, daemon=True, name="warm-up").start()

    # ================= UI protocol used by Brain =================
    def status(self, text: str, state: str = "working") -> None:
        log.info("[%s] %s", state, text)
        if self.session:
            self.overlay.show(text, state)

    def speak(self, text: str) -> None:
        self.last_exchange = time.time()
        if self.session:
            self.mouth.say(text)

    def busy_changed(self, busy: bool) -> None:
        if busy:
            self.hands.expected_pos = None
        AppHelper.callAfter(self._set_title)

    # ================= startup =================
    def _warm_up(self) -> None:
        perms = Hands.check_permissions(prompt=True)
        missing = [k.replace("_", " ") for k, ok in perms.items() if not ok]
        if missing:
            notify("Voice Pilot needs permission",
                   f"Allow {', '.join(missing)} in System Settings → Privacy & Security, then restart Pilot.")
        try:
            backend = self.ears.load()
            self.ears_ready = True
            log.info("speech model ready (%s)", backend)
        except Exception as e:
            log.exception("speech model failed")
            notify("Speech model didn't load", str(e)[:200])
        try:
            asyncio.run_coroutine_threadsafe(self.brain.start(), self.loop).result(timeout=180)
            self.brain_ready = True
            log.info("Claude ready")
        except Exception as e:
            notify("Couldn't connect to Claude",
                   "Open Terminal, run `claude`, sign in, then restart Pilot. " + str(e)[:120])
        AppHelper.callAfter(self._set_title)
        if self.session:
            self.overlay.show("Ready — say what you need", "listening")

    # ================= menu =================
    def _build_menu(self) -> None:
        self.toggle_item = rumps.MenuItem("Start listening   ⌥Space", callback=self.toggle_session)
        self.name_item = rumps.MenuItem(f"Only when I say “{self.settings.wake_name.capitalize()}”",
                                        callback=self._toggle_require_name)
        self.name_item.state = int(self.settings.require_name)

        self.speed_menu = rumps.MenuItem("Brain")
        labels = {"fast": "Fast (Haiku)", "balanced": "Balanced (Sonnet)", "smart": "Smart (Opus)"}
        for key in BRAIN_MODELS:
            item = rumps.MenuItem(labels[key], callback=lambda s, k=key: self._set_brain(k))
            item.state = int(self.settings.brain_speed == key)
            self.speed_menu.add(item)

        self.cursor_menu = rumps.MenuItem("Cursor speed")
        for key in ACTION_SPEEDS:
            item = rumps.MenuItem(key.capitalize(), callback=lambda s, k=key: self._set_cursor(k))
            item.state = int(self.settings.action_speed == key)
            self.cursor_menu.add(item)

        self.menu = [
            self.toggle_item,
            self.name_item,
            None,
            rumps.MenuItem("Approve (yes)", callback=lambda _: self._answer(True)),
            rumps.MenuItem("Deny (no)", callback=lambda _: self._answer(False)),
            None,
            self.speed_menu,
            self.cursor_menu,
            rumps.MenuItem("Edit my rules…", callback=lambda _: subprocess.Popen(["open", "-t", str(RULES_FILE)])),
            rumps.MenuItem("Reload rules (restart Claude session)", callback=self._restart_brain),
            rumps.MenuItem("Open log", callback=lambda _: subprocess.Popen(["open", "-t", str(LOG_FILE)])),
            None,
            rumps.MenuItem("Quit Voice Pilot", callback=self._quit),
        ]

    def _set_title(self) -> None:
        if not (self.ears_ready and self.brain_ready):
            t = "✈︎…"
        elif self.session:
            t = "✈︎ ●" if self.brain.busy else "✈︎ ○"
        else:
            t = "✈︎"
        self.title = t

    def _toggle_require_name(self, sender) -> None:
        self.settings.require_name = not self.settings.require_name
        sender.state = int(self.settings.require_name)
        self.settings.save()

    def _set_brain(self, key: str) -> None:
        for item in self.speed_menu.values():
            item.state = int(item.title.lower().startswith(key))
        asyncio.run_coroutine_threadsafe(self.brain.set_speed(key), self.loop)

    def _set_cursor(self, key: str) -> None:
        self.settings.action_speed = key
        self.settings.save()
        for item in self.cursor_menu.values():
            item.state = int(item.title.lower() == key)

    def _restart_brain(self, _=None) -> None:
        self.brain_ready = False
        self._set_title()

        def run():
            try:
                asyncio.run_coroutine_threadsafe(self.brain.restart(), self.loop).result(timeout=180)
                self.brain_ready = True
            finally:
                AppHelper.callAfter(self._set_title)

        threading.Thread(target=run, daemon=True).start()

    def _quit(self, _=None) -> None:
        self._end_session()
        try:
            asyncio.run_coroutine_threadsafe(self.brain.close(), self.loop).result(timeout=5)
        except Exception:
            pass
        rumps.quit_application()

    # ================= session on / off =================
    def toggle_session(self, _=None) -> None:
        if self.session:
            self._end_session()
        else:
            self._start_session()

    def _start_session(self) -> None:
        if not self.ears_ready:
            notify("Voice Pilot", "Still loading the speech model. Give it a few seconds.")
            return
        self.session = True
        self.ears.start()
        self.toggle_item.title = "Stop listening   ⌥Space"
        Mouth.sound("on")
        if self.brain_ready:
            self.overlay.show("Listening — say what you need", "listening")
        else:
            self.overlay.show("Connecting to Claude…", "thinking")
        self._set_title()

    def _end_session(self) -> None:
        if not self.session:
            return
        self.session = False
        self.ears.stop()
        self._stop_task(None)
        self.toggle_item.title = "Start listening   ⌥Space"
        self.overlay.hide()
        Mouth.sound("off")
        self._set_title()

    # ================= hearing =================
    def _on_speech(self) -> None:
        if self.session and not self.brain.busy and self.pending is None and not self.mouth.speaking:
            self.overlay.show("Hearing you…", "listening")

    def _on_text(self, text: str, started: float, ended: float) -> None:
        if not self.session:
            return
        echo = self.mouth.speaking or started < self.mouth.last_end + 0.25
        r = router.route(
            text,
            wake=self.settings.wake_name,
            require_name=self.settings.require_name,
            in_followup=time.time() - self.last_exchange < self.settings.follow_up_seconds,
            awaiting_confirmation=self.pending is not None,
        )
        log.info("heard %r -> %s %r%s", text, r.kind, r.arg or r.text, " (echo, dropped)" if echo else "")
        if echo and r.kind not in ("stop", "sleep"):
            return

        if r.kind == "ignore":
            if not self.brain.busy and self.pending is None:
                self.overlay.show("Listening", "listening")
            return
        if r.kind == "stop":
            self._stop_task("Stopped")
            return
        if r.kind == "sleep":
            AppHelper.callAfter(self._end_session)
            return
        if r.kind in ("confirm_yes", "confirm_no"):
            yes = r.kind == "confirm_yes"
            self._answer(yes)
            leftover = router.normalize(r.text)
            if not yes and leftover and not router._phrase_in(leftover, router.NO_WORDS):
                self._send(r.text)  # "no, send it to John instead"
            return

        self.last_exchange = time.time()
        if r.kind == "open_app":
            real = Hands.find_app(r.arg)
            if real:
                Mouth.sound("heard")
                self.overlay.show(f"Opening {real}", "acting")
                threading.Thread(target=self.hands.open_app, args=(real,), daemon=True).start()
                return
        if r.kind == "open_url":
            Mouth.sound("heard")
            self.overlay.show(f"Opening {r.arg}", "acting")
            threading.Thread(target=self.hands.open_url, args=(r.arg,), daemon=True).start()
            return
        self._send(r.text)

    def _send(self, text: str) -> None:
        if not self.brain_ready:
            self.overlay.show("Still connecting to Claude…", "error")
            return
        self.mouth.stop()
        Mouth.sound("heard")
        self.overlay.show(f"“{text}”", "thinking")
        self.last_exchange = time.time()
        asyncio.run_coroutine_threadsafe(self.brain.send(text), self.loop)

    # ================= confirmations =================
    async def _confirm(self, question: str) -> bool:
        if not self.session:
            return False
        fut = self.loop.create_future()
        self.pending = fut
        self.overlay.show(f"{question}? Say yes or no.", "confirm")
        Mouth.sound("ask")
        self.mouth.say(question + "?")
        try:
            ok = await asyncio.wait_for(fut, self.settings.confirm_timeout_s)
        except asyncio.TimeoutError:
            ok = False
            self.overlay.show("No answer, so I didn't do it.", "listening")
        finally:
            self.pending = None
        self.last_exchange = time.time()
        log.info("confirm %r -> %s", question, ok)
        return ok

    def _answer(self, yes: bool) -> None:
        def resolve():
            if self.pending is not None and not self.pending.done():
                self.pending.set_result(yes)
        self.loop.call_soon_threadsafe(resolve)

    # ================= stopping =================
    def _stop_task(self, message: str | None) -> None:
        self._answer(False)
        self.mouth.stop()
        asyncio.run_coroutine_threadsafe(self.brain.stop(), self.loop)
        if message and self.session:
            self.overlay.show(message, "listening")
            Mouth.sound("off")

    def _on_key(self, event) -> None:
        if time.time() - self.hands.last_synthetic < 0.3:
            return  # Pilot's own keystrokes
        code, flags = event.keyCode(), event.modifierFlags()
        if code == SPACE and flags & OPTION and not flags & (CMD | CTRL | SHIFT):
            self.toggle_session()
        elif code == ESC and self.session:
            now = time.time()
            if now - self.last_esc < 0.6:
                self.last_esc = 0.0
                self._stop_task("Stopped")
            else:
                self.last_esc = now

    def _watch_mouse(self) -> None:
        """If you move the mouse while Pilot is using it, Pilot lets go."""
        while True:
            time.sleep(0.15)
            ref = self.hands.expected_pos
            if not (self.session and self.brain.busy and ref and self.pending is None):
                continue
            if time.time() - self.hands.last_synthetic < 0.5:
                continue
            try:
                x, y = self.hands.mouse_pos()
            except Exception:
                continue
            if math.hypot(x - ref[0], y - ref[1]) > TAKEOVER_PX:
                self.hands.expected_pos = None
                self._stop_task("You've got control")


def run() -> None:
    PilotApp().run()
