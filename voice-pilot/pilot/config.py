"""Settings and the user's standing rules, stored in ~/.voice-pilot/."""

from __future__ import annotations

import json
from dataclasses import asdict, dataclass, fields
from pathlib import Path

HOME = Path.home() / ".voice-pilot"
SETTINGS_FILE = HOME / "settings.json"
RULES_FILE = HOME / "rules.md"
LOG_FILE = HOME / "pilot.log"

# Claude Code model aliases. "fast" answers quickest, "smart" handles hard tasks best.
BRAIN_MODELS = {"fast": "haiku", "balanced": "sonnet", "smart": "opus"}

# How quickly the cursor physically moves (Skydive calls this "action speed").
ACTION_SPEEDS = ("deliberate", "balanced", "fast")

DEFAULT_RULES = """\
# Voice Pilot standing rules
# Write plain sentences. Pilot follows these on every task.
# Changes apply the next time Pilot starts.

- Draft emails and messages, but never send them unless I say "send it".
- Use Outlook for email unless I name another app.
- Keep spoken answers to one short sentence.
"""


@dataclass
class Settings:
    wake_name: str = "pilot"
    # When True, Pilot only acts on speech that starts with the wake name
    # (or follows within follow_up_seconds of the last exchange).
    require_name: bool = False
    follow_up_seconds: float = 12.0
    brain_speed: str = "balanced"
    action_speed: str = "fast"
    voice: str = ""  # a macOS `say` voice name; empty means the system voice
    speech_rate: int = 215
    whisper_model: str = "mlx-community/whisper-large-v3-turbo"
    fallback_whisper_model: str = "small.en"
    vad_aggressiveness: int = 2  # 0-3, higher ignores more background noise
    early_silence_ms: int = 240  # start transcribing during the pause
    end_silence_ms: int = 500
    max_screenshot_width: int = 1280
    confirm_timeout_s: float = 30.0
    attach_screenshot: bool = True  # send what's on screen with every command

    @classmethod
    def load(cls) -> "Settings":
        HOME.mkdir(parents=True, exist_ok=True)
        if not RULES_FILE.exists():
            RULES_FILE.write_text(DEFAULT_RULES)
        if not SETTINGS_FILE.exists():
            s = cls()
            s.save()
            return s
        try:
            raw = json.loads(SETTINGS_FILE.read_text())
        except (OSError, json.JSONDecodeError):
            raw = {}
        known = {f.name for f in fields(cls)}
        s = cls(**{k: v for k, v in raw.items() if k in known})
        if s.brain_speed not in BRAIN_MODELS:
            s.brain_speed = "balanced"
        if s.action_speed not in ACTION_SPEEDS:
            s.action_speed = "fast"
        return s

    def save(self) -> None:
        HOME.mkdir(parents=True, exist_ok=True)
        SETTINGS_FILE.write_text(json.dumps(asdict(self), indent=2) + "\n")

    @property
    def model(self) -> str:
        return BRAIN_MODELS[self.brain_speed]


def load_rules() -> str:
    try:
        lines = RULES_FILE.read_text().splitlines()
    except OSError:
        return ""
    return "\n".join(l for l in lines if l.strip() and not l.lstrip().startswith("#"))
