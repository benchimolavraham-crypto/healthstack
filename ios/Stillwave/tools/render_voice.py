#!/usr/bin/env python3
"""Render Stillwave's guided scripts to natural-sounding speech, fully offline.

Uses Kokoro (https://github.com/hexgrad/kokoro), an open-weight (Apache-2.0) 82M-parameter
neural TTS model. The model only runs on this build machine; the app ships the resulting
audio files and never needs the network.

Setup (Linux):
    apt-get install -y espeak-ng ffmpeg
    pip install "kokoro>=0.9.4" soundfile numpy
    # misaki's English G2P needs spaCy's small English model:
    pip install https://huggingface.co/spacy/en_core_web_sm/resolve/main/en_core_web_sm-any-py3-none-any.whl

Run from ios/Stillwave:
    python3 tools/scripts_source.py          # regenerate Scripts.json if scripts changed
    python3 tools/render_voice.py            # renders every voice in VOICES
    python3 tools/render_voice.py --voice willow --only sleep.arrive.00   # spot-check

Output:
    Stillwave/Resources/Voices/<voice>_<line id with dots as underscores>.m4a  (24 kHz mono AAC)
    Stillwave/Resources/VoiceManifest.json  (durations + FNV-1a hash of each line's text)

Lines whose text hash already matches the manifest are skipped, so re-running after editing
a few lines only re-renders those lines. The app plays a recording only when its hash
matches the current text; anything else falls back to the iPhone's built-in voice.

Delivery: each "..." in the script is rendered as a deliberate pause rather than left to the
model, which gives the slow, spacious cadence experienced guides use.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "Stillwave", "Resources")
SCRIPTS = os.path.join(RESOURCES, "Scripts.json")
VOICE_DIR = os.path.join(RESOURCES, "Voices")
MANIFEST = os.path.join(RESOURCES, "VoiceManifest.json")
SAMPLE_RATE = 24000

# key: user-facing id; kokoro: Kokoro voice name; lang: 'a' American, 'b' British English.
VOICES = [
    {"key": "willow", "name": "Willow", "detail": "warm, soft", "kokoro": "af_heart", "lang": "a"},
    {"key": "rowan", "name": "Rowan", "detail": "calm, low", "kokoro": "am_michael", "lang": "a"},
]

# Slower for sleep, a little brisker for focus check-ins.
MODE_SPEED = {"sleep": 0.80, "deepRelaxation": 0.84, "meditate": 0.86, "stressRelief": 0.86, "focus": 0.90}
ELLIPSIS_PAUSE = 0.55     # seconds of silence for "..."
SENTENCE_PAUSE = 0.35     # extra silence after a full stop between chunks


def fnv1a32(text: str) -> str:
    h = 0x811C9DC5
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return f"{h:08x}"


def chunks(text: str):
    """Split on '...' so each pause is explicit. Returns [(chunk, pause_after)]."""
    parts = [p.strip() for p in re.split(r"\.\.\.", text)]
    out = []
    for i, part in enumerate(parts):
        if not part:
            continue
        last = i == len(parts) - 1
        if not last:
            out.append((part + ",", ELLIPSIS_PAUSE) if not part.endswith((",", ".", "?", "!")) else (part, ELLIPSIS_PAUSE))
        else:
            out.append((part, 0.0))
    return out


def trim(audio, threshold=0.004, pad=0.06):
    import numpy as np
    idx = np.where(np.abs(audio) > threshold)[0]
    if len(idx) == 0:
        return audio
    start = max(0, idx[0] - int(pad * SAMPLE_RATE))
    end = min(len(audio), idx[-1] + int(pad * 2 * SAMPLE_RATE))
    return audio[start:end]


def render_line(pipeline, voice, text, speed):
    import numpy as np
    pieces = []
    for chunk, pause in chunks(text):
        audio = []
        for _, _, a in pipeline(chunk, voice=voice, speed=speed, split_pattern=None):
            if a is not None:
                audio.append(a.numpy() if hasattr(a, "numpy") else np.asarray(a))
        if not audio:
            continue
        piece = trim(np.concatenate(audio).astype(np.float32))
        pieces.append(piece)
        if pause > 0:
            pieces.append(np.zeros(int(pause * SAMPLE_RATE), dtype=np.float32))
    if not pieces:
        raise RuntimeError(f"no audio for: {text!r}")
    out = np.concatenate(pieces)
    # 30 ms fade in/out to avoid clicks.
    n = int(0.03 * SAMPLE_RATE)
    ramp = np.linspace(0, 1, n, dtype=np.float32)
    out[:n] *= ramp
    out[-n:] *= ramp[::-1]
    return out


def encode(wav_path, m4a_path):
    # Gentle loudness normalisation so every line sits at the same level, then AAC.
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error", "-i", wav_path,
        "-af", "highpass=f=70,loudnorm=I=-19:TP=-2:LRA=7",
        "-ar", str(SAMPLE_RATE), "-ac", "1", "-c:a", "aac", "-b:a", "40k",
        "-movflags", "+faststart", m4a_path,
    ], check=True)


def duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "default=nw=1:nk=1", path], capture_output=True, text=True, check=True)
    return round(float(out.stdout.strip()), 3)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--voice", action="append", help="voice key(s) to render (default: all)")
    parser.add_argument("--only", action="append", help="line id(s) to render")
    parser.add_argument("--force", action="store_true", help="re-render even if hashes match")
    args = parser.parse_args()

    import soundfile as sf
    from kokoro import KPipeline

    with open(SCRIPTS) as f:
        book = json.load(f)
    lines = []
    for mode, script in book["modes"].items():
        for segment in script["segments"]:
            for line in segment["lines"]:
                lines.append((mode, line))
    # Sleep stories are read at the Sleep pace.
    for story in book.get("stories", []):
        for segment in story["segments"]:
            for line in segment["lines"]:
                lines.append(("sleep", line))

    manifest = {"sampleRate": SAMPLE_RATE, "voices": []}
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            manifest = json.load(f)
    existing = {v["key"]: v for v in manifest.get("voices", [])}
    os.makedirs(VOICE_DIR, exist_ok=True)

    pipelines = {}
    selected = [v for v in VOICES if not args.voice or v["key"] in args.voice]
    for voice in selected:
        if voice["lang"] not in pipelines:
            pipelines[voice["lang"]] = KPipeline(lang_code=voice["lang"])
        pipeline = pipelines[voice["lang"]]
        entry = existing.get(voice["key"], {"lines": {}})
        entry.update({"key": voice["key"], "name": voice["name"], "detail": voice["detail"]})
        rendered = 0
        for mode, line in lines:
            if args.only and line["id"] not in args.only:
                continue
            h = fnv1a32(line["text"])
            name = f"{voice['key']}_{line['id'].replace('.', '_').replace('-', '_')}"
            path = os.path.join(VOICE_DIR, name + ".m4a")
            old = entry["lines"].get(line["id"])
            if not args.force and old and old["hash"] == h and os.path.exists(path):
                continue
            audio = render_line(pipeline, voice["kokoro"], line["text"], MODE_SPEED.get(mode, 0.86))
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
                sf.write(tmp.name, audio, SAMPLE_RATE)
                encode(tmp.name, path)
                os.unlink(tmp.name)
            entry["lines"][line["id"]] = {"file": name, "duration": duration(path), "hash": h}
            rendered += 1
            print(f"[{voice['key']}] {line['id']}  {entry['lines'][line['id']]['duration']:.1f}s", flush=True)

        # Drop entries for lines that no longer exist.
        valid = {line["id"] for _, line in lines}
        for line_id in list(entry["lines"]):
            if line_id not in valid:
                stale = os.path.join(VOICE_DIR, entry["lines"][line_id]["file"] + ".m4a")
                if os.path.exists(stale):
                    os.unlink(stale)
                del entry["lines"][line_id]
        existing[voice["key"]] = entry
        print(f"{voice['name']}: rendered {rendered} lines", flush=True)

    order = [v["key"] for v in VOICES]
    manifest["sampleRate"] = SAMPLE_RATE
    manifest["voices"] = sorted(existing.values(), key=lambda v: order.index(v["key"]) if v["key"] in order else 99)
    with open(MANIFEST, "w") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
        f.write("\n")
    total = sum(os.path.getsize(os.path.join(VOICE_DIR, n)) for n in os.listdir(VOICE_DIR))
    print(f"Wrote {MANIFEST} ({total / 1e6:.1f} MB of audio)")


if __name__ == "__main__":
    sys.exit(main())
