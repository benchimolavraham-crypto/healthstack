"""On-screen overlay: a status pill at the top of the screen and a ring where Pilot clicks.

Both windows ignore the mouse, float above everything and are hidden from
screenshots, so they never get in Claude's way.
"""

from __future__ import annotations

import objc
from AppKit import (
    NSBackingStoreBuffered,
    NSBezierPath,
    NSColor,
    NSFont,
    NSMakeRect,
    NSPanel,
    NSScreen,
    NSStatusWindowLevel,
    NSTextField,
    NSView,
)
from PyObjCTools import AppHelper

BORDERLESS = 0
NONACTIVATING_PANEL = 1 << 7
ALL_SPACES = 1 << 0
STATIONARY = 1 << 4
FULLSCREEN_AUX = 1 << 8
SHARING_NONE = 0
TRUNCATE_TAIL = 4

COLORS = {
    "listening": (0.20, 0.78, 0.35),
    "thinking": (0.30, 0.58, 1.00),
    "acting": (1.00, 0.62, 0.12),
    "confirm": (1.00, 0.84, 0.00),
    "done": (0.20, 0.78, 0.35),
    "error": (1.00, 0.27, 0.23),
}


class PillView(NSView):
    def initWithFrame_(self, frame):
        self = objc.super(PillView, self).initWithFrame_(frame)
        if self is None:
            return None
        self.dot = COLORS["listening"]
        return self

    def drawRect_(self, rect):
        b = self.bounds()
        r = b.size.height / 2
        NSColor.colorWithCalibratedWhite_alpha_(0.07, 0.88).set()
        NSBezierPath.bezierPathWithRoundedRect_xRadius_yRadius_(b, r, r).fill()
        red, green, blue = self.dot
        NSColor.colorWithCalibratedRed_green_blue_alpha_(red, green, blue, 1.0).set()
        d = 10
        NSBezierPath.bezierPathWithOvalInRect_(NSMakeRect(16, (b.size.height - d) / 2, d, d)).fill()


class RingView(NSView):
    def initWithFrame_(self, frame):
        self = objc.super(RingView, self).initWithFrame_(frame)
        if self is None:
            return None
        self.pt = None
        return self

    def drawRect_(self, rect):
        if self.pt is None:
            return
        x, y = self.pt
        NSColor.colorWithCalibratedRed_green_blue_alpha_(1.0, 0.62, 0.12, 0.95).set()
        ring = NSBezierPath.bezierPathWithOvalInRect_(NSMakeRect(x - 18, y - 18, 36, 36))
        ring.setLineWidth_(3.0)
        ring.stroke()
        NSColor.colorWithCalibratedRed_green_blue_alpha_(1.0, 0.62, 0.12, 0.35).set()
        NSBezierPath.bezierPathWithOvalInRect_(NSMakeRect(x - 7, y - 7, 14, 14)).fill()


def _panel(rect):
    p = NSPanel.alloc().initWithContentRect_styleMask_backing_defer_(
        rect, BORDERLESS | NONACTIVATING_PANEL, NSBackingStoreBuffered, False)
    p.setOpaque_(False)
    p.setBackgroundColor_(NSColor.clearColor())
    p.setIgnoresMouseEvents_(True)
    p.setLevel_(NSStatusWindowLevel)
    p.setHasShadow_(False)
    p.setHidesOnDeactivate_(False)
    p.setCollectionBehavior_(ALL_SPACES | STATIONARY | FULLSCREEN_AUX)
    try:
        p.setSharingType_(SHARING_NONE)
    except Exception:
        pass
    return p


class Overlay:
    """Create on the main thread. show/hide/ring_at are safe from any thread."""

    def __init__(self) -> None:
        screen = NSScreen.mainScreen()
        f, vf = screen.frame(), screen.visibleFrame()
        self.screen_h = f.size.height
        w, h = 600, 40
        x = f.origin.x + (f.size.width - w) / 2
        y = vf.origin.y + vf.size.height - h - 8

        self.pill = _panel(NSMakeRect(x, y, w, h))
        self.pill_view = PillView.alloc().initWithFrame_(NSMakeRect(0, 0, w, h))
        self.label = NSTextField.labelWithString_("")
        self.label.setFrame_(NSMakeRect(34, 10, w - 50, 20))
        self.label.setTextColor_(NSColor.whiteColor())
        self.label.setFont_(NSFont.systemFontOfSize_(14))
        self.label.setLineBreakMode_(TRUNCATE_TAIL)
        self.pill_view.addSubview_(self.label)
        self.pill.setContentView_(self.pill_view)

        self.ring = _panel(f)
        self.ring_view = RingView.alloc().initWithFrame_(NSMakeRect(0, 0, f.size.width, f.size.height))
        self.ring.setContentView_(self.ring_view)
        self.ring.orderFrontRegardless()
        self._ring_token = 0

    # ----- thread-safe API -----
    def show(self, text: str, state: str = "listening") -> None:
        AppHelper.callAfter(self._show, text, state)

    def hide(self) -> None:
        AppHelper.callAfter(self.pill.orderOut_, None)

    def ring_at(self, x_points: float, y_points_from_top: float) -> None:
        AppHelper.callAfter(self._ring, x_points, self.screen_h - y_points_from_top)

    # ----- main thread -----
    def _show(self, text: str, state: str) -> None:
        self.pill_view.dot = COLORS.get(state, COLORS["thinking"])
        self.label.setStringValue_(text)
        self.pill_view.setNeedsDisplay_(True)
        self.pill.orderFrontRegardless()

    def _ring(self, x: float, y: float) -> None:
        self._ring_token += 1
        token = self._ring_token
        self.ring_view.pt = (x, y)
        self.ring_view.setNeedsDisplay_(True)
        AppHelper.callLater(0.7, self._clear_ring, token)

    def _clear_ring(self, token: int) -> None:
        if token == self._ring_token:
            self.ring_view.pt = None
            self.ring_view.setNeedsDisplay_(True)
