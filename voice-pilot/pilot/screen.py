"""Fast screen capture.

Uses ScreenCaptureKit (macOS 14+), which returns a frame in tens of
milliseconds, and falls back to the `screencapture` command if that fails.
Also gives a cheap "did the screen change?" fingerprint, used to verify
clicks and to skip sending identical screenshots (ideas from Freefall's
FrameGate.swift and Opensky's codex.js frame hashing, both MIT).
"""

from __future__ import annotations

import logging
import os
import subprocess
import tempfile
import threading
import time

from PIL import Image, ImageChops, ImageStat

log = logging.getLogger("pilot.screen")

try:  # optional, macOS 14+
    import ScreenCaptureKit as SCK
    import Quartz
except Exception:  # pragma: no cover - not on this Mac
    SCK = None
    Quartz = None


def fingerprint(img: Image.Image) -> Image.Image:
    """Tiny grayscale copy used to compare frames."""
    return img.convert("L").resize((128, 80), Image.BILINEAR)


def difference(a: Image.Image | None, b: Image.Image | None) -> float:
    """0.0 = identical, 1.0 = completely different."""
    if a is None or b is None:
        return 1.0
    stat = ImageStat.Stat(ImageChops.difference(a, b))
    return stat.mean[0] / 255.0


def changed(a: Image.Image | None, b: Image.Image | None, threshold: float = 0.004) -> bool:
    return difference(a, b) > threshold


class Screen:
    def __init__(self) -> None:
        self._display = None
        self._display_at = 0.0
        self.use_sck = SCK is not None
        self.lock = threading.Lock()

    # ------------- ScreenCaptureKit -------------
    def _main_display(self):
        if self._display is not None and time.time() - self._display_at < 60:
            return self._display
        done = threading.Event()
        box: dict = {}

        def handler(content, error):
            box["content"], box["error"] = content, error
            done.set()

        SCK.SCShareableContent.getShareableContentWithCompletionHandler_(handler)
        if not done.wait(3) or box.get("content") is None:
            raise RuntimeError(f"no shareable content: {box.get('error')}")
        main_id = Quartz.CGMainDisplayID()
        displays = list(box["content"].displays())
        self._display = next((d for d in displays if d.displayID() == main_id), displays[0])
        self._display_at = time.time()
        return self._display

    def _grab_sck(self, width: int) -> Image.Image:
        display = self._main_display()
        height = round(display.height() * width / display.width())
        flt = SCK.SCContentFilter.alloc().initWithDisplay_excludingWindows_(display, [])
        cfg = SCK.SCStreamConfiguration.alloc().init()
        cfg.setWidth_(width)
        cfg.setHeight_(height)
        cfg.setShowsCursor_(False)
        done = threading.Event()
        box: dict = {}

        def handler(image, error):
            box["image"], box["error"] = image, error
            done.set()

        SCK.SCScreenshotManager.captureImageWithFilter_configuration_completionHandler_(flt, cfg, handler)
        if not done.wait(3) or box.get("image") is None:
            raise RuntimeError(f"capture failed: {box.get('error')}")
        return _cgimage_to_pil(box["image"])

    # ------------- fallback -------------
    @staticmethod
    def _grab_cli(width: int) -> Image.Image:
        fd, path = tempfile.mkstemp(suffix=".jpg")
        os.close(fd)
        try:
            subprocess.run(["screencapture", "-x", "-m", "-t", "jpg", path], check=True, timeout=10)
            img = Image.open(path).convert("RGB")
            img.load()
        finally:
            try:
                os.unlink(path)
            except OSError:
                pass
        h = round(img.height * width / img.width)
        return img.resize((width, h), Image.BILINEAR)

    def grab(self, width: int) -> Image.Image:
        """Main display, scaled to `width` pixels wide (aspect kept)."""
        with self.lock:
            if self.use_sck:
                try:
                    return self._grab_sck(width)
                except Exception as e:
                    log.warning("ScreenCaptureKit failed (%s); using screencapture", e)
                    self.use_sck = False
            return self._grab_cli(width)

    @property
    def fast(self) -> bool:
        return self.use_sck


def _cgimage_to_pil(cg) -> Image.Image:
    w, h = Quartz.CGImageGetWidth(cg), Quartz.CGImageGetHeight(cg)
    row = Quartz.CGImageGetBytesPerRow(cg)
    data = Quartz.CGDataProviderCopyData(Quartz.CGImageGetDataProvider(cg))
    img = Image.frombuffer("RGBA", (w, h), bytes(data), "raw", "BGRA", row, 1)
    return img.convert("RGB")
