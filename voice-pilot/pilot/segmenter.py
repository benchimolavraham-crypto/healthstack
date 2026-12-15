"""Cuts a continuous microphone stream into utterances using voice-activity flags.

Pure Python so it can be tested without a microphone.
"""

from __future__ import annotations

from collections import deque


class Segmenter:
    """Feed 30 ms frames with an is_speech flag; get back whole utterances.

    Speech starts when `start_frames` of the last `window` frames are speech.
    It ends after `end_silence_ms` of silence or at `max_ms`. A short pre-roll
    keeps the first syllable that the voice detector was slow to catch.
    """

    def __init__(
        self,
        frame_ms: int = 30,
        start_frames: int = 5,
        window: int = 8,
        end_silence_ms: int = 650,
        preroll_ms: int = 300,
        max_ms: int = 30_000,
        min_speech_ms: int = 240,
    ) -> None:
        self.frame_ms = frame_ms
        self.start_frames = start_frames
        self.end_frames = max(1, end_silence_ms // frame_ms)
        self.max_frames = max_ms // frame_ms
        self.min_speech_frames = max(1, min_speech_ms // frame_ms)
        self.recent: deque[tuple[bytes, bool]] = deque(maxlen=max(window, preroll_ms // frame_ms))
        self.window = window
        self.active = False
        self.frames: list[bytes] = []
        self.speech_frames = 0
        self.silence_run = 0

    def reset(self) -> None:
        self.recent.clear()
        self.active = False
        self.frames = []
        self.speech_frames = 0
        self.silence_run = 0

    def push(self, frame: bytes, is_speech: bool) -> bytes | None:
        """Returns the utterance audio when one has just finished, else None."""
        if not self.active:
            self.recent.append((frame, is_speech))
            last = list(self.recent)[-self.window:]
            if sum(1 for _, s in last if s) >= self.start_frames:
                self.active = True
                self.frames = [f for f, _ in self.recent]
                self.speech_frames = sum(1 for _, s in self.recent if s)
                self.silence_run = 0
                self.recent.clear()
            return None

        self.frames.append(frame)
        if is_speech:
            self.speech_frames += 1
            self.silence_run = 0
        else:
            self.silence_run += 1

        if self.silence_run >= self.end_frames or len(self.frames) >= self.max_frames:
            audio = b"".join(self.frames)
            enough = self.speech_frames >= self.min_speech_frames
            self.active = False
            self.frames = []
            self.speech_frames = 0
            self.silence_run = 0
            return audio if enough else None
        return None
