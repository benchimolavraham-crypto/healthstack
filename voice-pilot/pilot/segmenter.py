"""Cuts a continuous microphone stream into utterances using voice-activity flags.

Pure Python so it can be tested without a microphone.

Early transcription (idea from Freefall's audio/early.py and Opensky's
app/speech.js, both MIT): a short pause first emits a *tentative* utterance so
transcription can start while we wait to be sure the speaker has finished. If
they keep talking, a *resume* event cancels it; if the silence holds, *final*
confirms it.
"""

from __future__ import annotations

from collections import deque

TENTATIVE, FINAL, RESUME = "tentative", "final", "resume"


class Segmenter:
    """Feed 30 ms frames with an is_speech flag; get back (event, audio) tuples.

    Events: ("tentative", audio) after `early_silence_ms` of quiet,
    ("resume", b"") if speech comes back after a tentative, and
    ("final", audio) after `end_silence_ms` of quiet or at `max_ms`.
    """

    def __init__(
        self,
        frame_ms: int = 30,
        start_frames: int = 5,
        window: int = 8,
        early_silence_ms: int = 240,
        end_silence_ms: int = 500,
        preroll_ms: int = 300,
        max_ms: int = 30_000,
        min_speech_ms: int = 240,
    ) -> None:
        self.frame_ms = frame_ms
        self.start_frames = start_frames
        self.early_frames = max(1, early_silence_ms // frame_ms)
        self.end_frames = max(self.early_frames + 1, end_silence_ms // frame_ms)
        self.max_frames = max_ms // frame_ms
        self.min_speech_frames = max(1, min_speech_ms // frame_ms)
        self.recent: deque[tuple[bytes, bool]] = deque(maxlen=max(window, preroll_ms // frame_ms))
        self.window = window
        self.reset()

    def reset(self) -> None:
        self.recent.clear()
        self.active = False
        self.frames: list[bytes] = []
        self.speech_frames = 0
        self.silence_run = 0
        self.tentative_sent = False
        self.speech_end = 0  # index into frames just after the last speech frame

    def push(self, frame: bytes, is_speech: bool) -> tuple[str, bytes] | None:
        if not self.active:
            self.recent.append((frame, is_speech))
            last = list(self.recent)[-self.window:]
            if sum(1 for _, s in last if s) >= self.start_frames:
                self.active = True
                self.frames = [f for f, _ in self.recent]
                self.speech_frames = sum(1 for _, s in self.recent if s)
                self.speech_end = len(self.frames)
                self.silence_run = 0
                self.tentative_sent = False
                self.recent.clear()
            return None

        self.frames.append(frame)
        if is_speech:
            self.speech_frames += 1
            self.silence_run = 0
            self.speech_end = len(self.frames)
            if self.tentative_sent:
                self.tentative_sent = False
                return (RESUME, b"")
            return None

        self.silence_run += 1
        enough = self.speech_frames >= self.min_speech_frames
        if self.silence_run >= self.end_frames or len(self.frames) >= self.max_frames:
            audio = self._audio()
            self.active = False
            self.frames = []
            self.speech_frames = 0
            self.silence_run = 0
            self.tentative_sent = False
            return (FINAL, audio) if enough else None
        if self.silence_run == self.early_frames and enough and not self.tentative_sent:
            self.tentative_sent = True
            return (TENTATIVE, self._audio())
        return None

    def _audio(self) -> bytes:
        # Speech plus a little trailing quiet; identical for tentative and final
        # so a tentative transcript can stand in for the final one.
        end = min(len(self.frames), self.speech_end + self.early_frames)
        return b"".join(self.frames[:end])
