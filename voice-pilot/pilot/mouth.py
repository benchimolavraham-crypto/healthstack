"""Speaks short replies with the Mac's built-in voice, and plays small sounds."""

from __future__ import annotations

import subprocess
import threading
import time

from .config import Settings

SOUNDS = {
    "on": "/System/Library/Sounds/Tink.aiff",
    "heard": "/System/Library/Sounds/Pop.aiff",
    "ask": "/System/Library/Sounds/Glass.aiff",
    "off": "/System/Library/Sounds/Bottle.aiff",
    "error": "/System/Library/Sounds/Basso.aiff",
}


class Mouth:
    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self.proc: subprocess.Popen | None = None
        self.lock = threading.Lock()
        self.last_end = 0.0

    @property
    def speaking(self) -> bool:
        with self.lock:
            return self.proc is not None and self.proc.poll() is None

    def say(self, text: str) -> None:
        self.stop()
        cmd = ["say", "-r", str(self.settings.speech_rate)]
        if self.settings.voice:
            cmd += ["-v", self.settings.voice]
        cmd.append(text)
        with self.lock:
            self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            proc = self.proc
        threading.Thread(target=self._wait, args=(proc,), daemon=True).start()

    def _wait(self, proc: subprocess.Popen) -> None:
        proc.wait()
        self.last_end = time.time()

    def stop(self) -> None:
        with self.lock:
            if self.proc is not None and self.proc.poll() is None:
                self.proc.terminate()
                self.last_end = time.time()
            self.proc = None

    @staticmethod
    def sound(name: str) -> None:
        path = SOUNDS.get(name)
        if path:
            subprocess.Popen(["afplay", "-v", "0.35", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
