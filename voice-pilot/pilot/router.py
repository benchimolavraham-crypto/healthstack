"""Decides what to do with each transcript, locally and instantly.

Only speech that needs Claude goes to Claude. Stop words, yes/no answers,
background noise and simple "open X" commands are handled here in microseconds.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

# Things Whisper invents from silence or noise.
HALLUCINATIONS = {
    "", "you", "thank you", "thanks", "thanks for watching", "thank you for watching",
    "bye", "subtitles by the amaraorg community", "please subscribe", "so", "oh",
}

FILLERS = {
    "uh", "um", "hmm", "mm", "ok", "okay", "yeah", "yes", "no", "right", "sure",
    "huh", "what", "wow", "nice", "cool", "alright", "all right", "great", "got it",
}

STOP_PHRASES = {
    "stop", "stop stop", "stop it", "stop that", "cancel", "cancel that", "abort",
    "never mind", "nevermind", "hold on", "wait", "wait wait", "hold up", "pause",
    "quit it", "halt", "freeze",
}

SLEEP_PHRASES = {
    "stop listening", "go to sleep", "mute", "mute yourself", "that's all",
    "thats all", "goodbye", "good bye", "you can stop listening", "turn off",
}

YES_WORDS = {
    "yes", "yeah", "yep", "yup", "sure", "ok", "okay", "do it", "go ahead", "send it",
    "confirm", "confirmed", "approve", "approved", "correct", "go", "yes please",
    "please do", "affirmative", "absolutely", "send", "delete it", "pay it", "post it",
}
NO_WORDS = {
    "no", "nope", "nah", "don't", "dont", "do not", "cancel", "stop", "deny",
    "wait", "hold on", "never mind", "nevermind", "negative", "not yet",
}

_URL_RE = re.compile(
    r"^(?:go to|open|pull up|load)\s+(?P<site>(?:https?://)?[a-z0-9-]+(?:\.[a-z0-9-]+)*"
    r"\.(?:com|org|net|io|ai|co|gov|edu|app|dev|us)(?:/\S*)?)$"
)
_APP_RE = re.compile(r"^(?:open|launch|start|pull up|switch to|go to)\s+(?:the\s+)?(?P<app>.+?)(?:\s+app)?$")
# Words that mean "open a thing inside an app", which is a job for Claude.
_NOT_AN_APP = re.compile(
    r"\b(email|emails|mail from|file|files|folder|document|doc|tab|tabs|message|messages|"
    r"spreadsheet|sheet|deal|contact|record|link|website|page|my|the last|latest|new)\b"
)


@dataclass
class Route:
    kind: str  # ignore | stop | sleep | confirm_yes | confirm_no | open_app | open_url | agent
    text: str = ""
    arg: str = ""


def normalize(text: str) -> str:
    t = text.lower().replace("’", "'")
    t = re.sub(r"[^\w\s'./:-]", " ", t)
    t = re.sub(r"\s+", " ", t).strip()
    return t.strip(".")


def _clean(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def strip_wake(text: str, wake: str) -> tuple[bool, str]:
    """Return (addressed_by_name, text_without_the_name)."""
    wake = re.escape(wake.lower())
    m = re.match(rf"^\s*(?:hey|hi|ok|okay|yo)?[\s,]*{wake}\b[\s,.!?:-]*", text, re.IGNORECASE)
    if m:
        return True, _clean(text[m.end():])
    return False, _clean(text)


def _phrase_in(n: str, phrases: set[str], max_extra_words: int = 0) -> bool:
    if n in phrases:
        return True
    if max_extra_words:
        words = n.split()
        for size in (3, 2, 1):
            head = " ".join(words[:size])
            if head in phrases and len(words) - size <= max_extra_words:
                return True
    return False


def route(
    text: str,
    *,
    wake: str = "pilot",
    require_name: bool = False,
    in_followup: bool = False,
    awaiting_confirmation: bool = False,
) -> Route:
    addressed, rest = strip_wake(text, wake)
    n = normalize(rest)

    if not n or (n in HALLUCINATIONS and not addressed):
        return Route("ignore")

    if awaiting_confirmation:
        if _phrase_in(n, NO_WORDS, max_extra_words=12):
            return Route("confirm_no", text=rest)
        if _phrase_in(n, YES_WORDS, max_extra_words=4):
            return Route("confirm_yes", text=rest)
        # Anything else while a question is open: treat as "no, do this instead".
        return Route("confirm_no", text=rest)

    if _phrase_in(n, SLEEP_PHRASES):
        return Route("sleep")
    if _phrase_in(n, STOP_PHRASES, max_extra_words=1):
        return Route("stop")

    if require_name and not addressed and not in_followup:
        return Route("ignore")
    if not addressed and n in FILLERS:
        return Route("ignore")
    if addressed and not n:
        return Route("ignore")

    m = _URL_RE.match(n)
    if m:
        site = m.group("site")
        if not site.startswith("http"):
            site = "https://" + site
        return Route("open_url", text=rest, arg=site)

    m = _APP_RE.match(n)
    if m:
        app = m.group("app").strip()
        if len(app.split()) <= 3 and not _NOT_AN_APP.search(app):
            return Route("open_app", text=rest, arg=app)

    return Route("agent", text=rest)
