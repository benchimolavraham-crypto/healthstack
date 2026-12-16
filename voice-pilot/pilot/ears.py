"""Always-on listening: microphone -> voice detection -> local transcription.

Audio never leaves the Mac. Only the finished text of what you said is passed on.
"""

from __future__ import annotations

import logging
import queue
import threading
import time
from typing import Callable

import numpy as np
import sounddevice as sd
import webrtcvad

from .config import Settings
from .segmenter import FINAL, RESUME, TENTATIVE, Segmenter

log = logging.getLogger("pilot.ears")

RATE = 16_000
FRAME = 480  # 30 ms


class Transcriber:
    """Whisper on the Mac. Uses MLX on Apple Silicon, faster-whisper elsewhere."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self.backend = None
        self.model = None

    def load(self) -> str:
        try:
            import mlx_whisper  # noqa: F401

            self.backend = "mlx"
        except ImportError:
            from faster_whisper import WhisperModel

            self.model = WhisperModel(self.settings.fallback_whisper_model, compute_type="int8")
            self.backend = "faster-whisper"
        # Warm up so the first real command isn't slow.
        self.transcribe(np.zeros(RATE // 2, dtype=np.float32))
        return self.backend

    def transcribe(self, audio: np.ndarray) -> str:
        prompt = f"{self.settings.wake_name.capitalize()}, open Outlook and draft a reply."
        if self.backend == "mlx":
            import mlx_whisper

            out = mlx_whisper.transcribe(
                audio,
                path_or_hf_repo=self.settings.whisper_model,
                language="en",
                initial_prompt=prompt,
                condition_on_previous_text=False,
                temperature=0.0,
            )
            return str(out.get("text", "")).strip()
        segments, _ = self.model.transcribe(
            audio, language="en", beam_size=1, initial_prompt=prompt,
            condition_on_previous_text=False, vad_filter=False,
        )
        return " ".join(s.text.strip() for s in segments).strip()


class Ears:
    def __init__(self, settings: Settings, on_text: Callable[[str, float, float], None],
                 on_speech: Callable[[], None] | None = None) -> None:
        self.settings = settings
        self.on_text = on_text  # (text, started_at, ended_at)
        self.on_speech = on_speech
        self.vad = webrtcvad.Vad(settings.vad_aggressiveness)
        self.seg = Segmenter(early_silence_ms=settings.early_silence_ms, end_silence_ms=settings.end_silence_ms)
        self.frames: queue.Queue[bytes] = queue.Queue(maxsize=2000)
        self.utterances: queue.Queue[tuple[int, str, bytes, float, float]] = queue.Queue()
        self.transcriber = Transcriber(settings)
        self.stream: sd.RawInputStream | None = None
        self.running = False
        self.muted = False
        self._threads: list[threading.Thread] = []

    def load(self) -> str:
        return self.transcriber.load()

    def start(self) -> None:
        if self.running:
            return
        self.running = True
        self.seg.reset()
        self.stream = sd.RawInputStream(samplerate=RATE, blocksize=FRAME, channels=1, dtype="int16",
                                        callback=self._callback)
        self.stream.start()
        for target in (self._segment_loop, self._transcribe_loop):
            t = threading.Thread(target=target, daemon=True)
            t.start()
            self._threads.append(t)

    def stop(self) -> None:
        self.running = False
        if self.stream:
            self.stream.stop()
            self.stream.close()
            self.stream = None
        self._threads.clear()

    def _callback(self, indata, frames, time_info, status) -> None:
        if self.muted:
            return
        try:
            self.frames.put_nowait(bytes(indata))
        except queue.Full:
            pass

    def _segment_loop(self) -> None:
        started = 0.0
        was_active = False
        uid = 0
        while self.running:
            try:
                frame = self.frames.get(timeout=0.2)
            except queue.Empty:
                continue
            if len(frame) != FRAME * 2:
                continue
            try:
                speech = self.vad.is_speech(frame, RATE)
            except Exception:
                speech = False
            event = self.seg.push(frame, speech)
            if self.seg.active and not was_active:
                uid += 1
                started = time.time() - 0.3
                if self.on_speech:
                    self.on_speech()
            was_active = self.seg.active
            if event:
                kind, audio = event
                self.utterances.put((uid, kind, audio, started, time.time()))

    def _transcribe_loop(self) -> None:
        """Transcribes tentatives early; a final reuses the tentative text if
        the speaker didn't resume, so the wait for silence overlaps with Whisper."""
        tentative: dict[int, str] = {}
        while self.running:
            try:
                uid, kind, audio, t0, t1 = self.utterances.get(timeout=0.2)
            except queue.Empty:
                continue
            if kind == RESUME:
                tentative.pop(uid, None)
                continue
            if kind == FINAL and uid in tentative:
                text = tentative.pop(uid)
                log.info("heard (early transcript reused): %r", text)
            else:
                pcm = np.frombuffer(audio, dtype=np.int16).astype(np.float32) / 32768.0
                begin = time.time()
                try:
                    text = self.transcriber.transcribe(pcm)
                except Exception:
                    log.exception("transcription failed")
                    continue
                log.info("%s (%.1fs audio, %.2fs whisper): %r", kind, len(pcm) / RATE, time.time() - begin, text)
                if kind == TENTATIVE:
                    # Keep it only if no resume arrived while we were transcribing.
                    if not self._resumed_since(uid):
                        tentative = {uid: text}
                    continue
            if text:
                self.on_text(text, t0, time.time())

    def _resumed_since(self, uid: int) -> bool:
        """Peek at queued events for a resume of this utterance."""
        with self.utterances.mutex:
            return any(item[0] == uid and item[1] == RESUME for item in self.utterances.queue)
