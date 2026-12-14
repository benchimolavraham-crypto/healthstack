#!/usr/bin/env python3
"""Render Stillwave's guided scripts in the Chatterbox default voice ("Hazel", Premium), offline.

Chatterbox (Resemble AI, MIT licence) is a 0.5B Llama-backbone TTS with an S3Gen flow-matching
decoder. Hazel is Chatterbox's built-in default voice: no reference audio, no voice cloning. The
model only runs on this build machine; the app ships the resulting audio files.

Settings (same as the round-2 sample the owner picked,
tools/voice_samples/round2/chatterbox_default_slow.mp3):
    model        ResembleAI/chatterbox (ChatterboxTTS.from_pretrained, built-in conditionals)
    exaggeration 0.25   cfg_weight 0.2   temperature 0.6
    seed         torch.manual_seed fixed per line and chunk, so a re-run reproduces a take
Chatterbox embeds an inaudible Perth watermark in all output; it is left in.

Setup (Linux, CPU only; a 4-core machine renders about 6x slower than real time):
    apt-get install -y ffmpeg
    python3.12 -m venv venv && . venv/bin/activate
    pip install "setuptools<81"        # resemble-perth still imports pkg_resources
    pip install chatterbox-tts soundfile scipy     # pulls torch 2.6, transformers
    export HF_HUB_DISABLE_XET=1        # plain HTTPS downloads from Hugging Face

Run from ios/Stillwave (a few hours; it can be stopped and re-run at any time):
    python tools/render_voice_chatterbox.py
    python tools/render_voice_chatterbox.py --only sleep.arrive.00 --force   # spot-check one line
    python tools/render_voice_chatterbox.py --encode-only   # encode what's cached so far

Conventions follow tools/render_voice.py: lines come from Stillwave/Resources/Scripts.json; each
line is split on "..." and every chunk is rendered on its own with an explicit 0.55 s silence
between chunks; trim(), 30 ms fades and the same ffmpeg encode chain (highpass 70 Hz,
loudnorm I=-19, 24 kHz mono AAC 40 kbps, faststart).

Quality check: every rendered line is transcribed with Whisper base.en (openai/whisper-base.en via
transformers) and compared word by word with the script. A line is re-rendered with a different
seed (up to 4 more times, 12 for lines made only of one- and two-word chunks, keeping the best take) if the word error rate is above 0.15, or its length
is under 0.5x or over 1.8x the same line in the "willow" voice.

Pacing: each mode gets one ffmpeg atempo factor (never below 0.85) so its total length lands near
Willow's for that mode, keeping sleep the slowest. If Hazel is already as slow as Willow the factor
is 1.0 (never sped up).

Output:
    Stillwave/Resources/Voices/hazel_<line id with . and - as _>.m4a
    tools/voice_manifests/hazel.json  (one VoiceManifest.json "voices" entry; merge it by hand)

Resumable: un-encoded takes are cached (default ~/.cache/stillwave/chatterbox_hazel, keyed by line
id and text hash), and a line whose m4a and manifest hash already match is not rendered again.
"""
import argparse
import json
import math
import os
import re
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "Stillwave", "Resources")
SCRIPTS = os.path.join(RESOURCES, "Scripts.json")
VOICE_DIR = os.path.join(RESOURCES, "Voices")
MANIFEST = os.path.join(RESOURCES, "VoiceManifest.json")
OUT_MANIFEST = os.path.join(ROOT, "tools", "voice_manifests", "hazel.json")
SAMPLE_RATE = 24000

VOICE = {"key": "hazel", "name": "Hazel", "detail": "low, slow", "premium": True}
REFERENCE_VOICE = "willow"
WHISPER = "openai/whisper-base.en"
EXAGGERATION, CFG_WEIGHT, TEMPERATURE = 0.25, 0.2, 0.6

ELLIPSIS_PAUSE = 0.55     # seconds of silence for "..."
MIN_TEMPO = 0.85          # never slow speech more than this
MAX_WER = 0.15
MIN_RATIO, MAX_RATIO = 0.5, 1.8
RETRIES = 4
SHORT_RETRIES = 12       # one- and two-word lines are cheap and the model is flakier on them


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


def encode(wav_path, m4a_path, tempo=1.0):
    # Same chain as render_voice.py, with an optional gentle slow-down first.
    chain = "highpass=f=70,loudnorm=I=-19:TP=-2:LRA=7"
    if abs(tempo - 1.0) > 1e-3:
        chain = f"atempo={tempo:.4f}," + chain
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error", "-i", wav_path,
        "-af", chain,
        "-ar", str(SAMPLE_RATE), "-ac", "1", "-c:a", "aac", "-b:a", "40k",
        "-movflags", "+faststart", m4a_path,
    ], check=True)


def duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "default=nw=1:nk=1", path], capture_output=True, text=True, check=True)
    return round(float(out.stdout.strip()), 3)


NUMBERS = {str(i): w for i, w in enumerate(
    "zero one two three four five six seven eight nine ten eleven twelve".split())}


def words(text):
    text = text.lower().replace("’", "'").replace("-", " ").replace("good night", "goodnight")
    text = re.sub(r"[^a-z0-9' ]+", " ", text)
    # Whisper writes numbers as digits ("Ten..." -> "10."), so spell them out before comparing.
    return [NUMBERS.get(w.strip("'"), w.strip("'")) for w in text.split() if w.strip("'")]


def wer(ref, hyp):
    r, h = words(ref), words(hyp)
    if not r:
        return 0.0
    prev = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        cur = [i] + [0] * len(h)
        for j in range(1, len(h) + 1):
            cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (r[i - 1] != h[j - 1]))
        prev = cur
    return prev[-1] / len(r)


class Chatterbox:
    def __init__(self, threads):
        import torch
        from chatterbox.tts import ChatterboxTTS
        torch.set_num_threads(threads)
        self.torch = torch
        self.model = ChatterboxTTS.from_pretrained(device="cpu")
        assert self.model.sr == SAMPLE_RATE

    def chunk(self, text, seed):
        self.torch.manual_seed(seed)
        with self.torch.inference_mode():
            wav = self.model.generate(text, exaggeration=EXAGGERATION, cfg_weight=CFG_WEIGHT,
                                      temperature=TEMPERATURE)
        return wav.squeeze().cpu().numpy().astype("float32")

    def render_line(self, text, seed):
        import numpy as np
        pieces = []
        for k, (chunk, pause) in enumerate(chunks(text)):
            if len(chunk.split()) == 1:
                # Chatterbox often mumbles a lone word ending in a comma ("Eight,"); a full stop
                # reads far more reliably. The pause after it is still the explicit silence.
                chunk = chunk.rstrip(",") + "." if chunk[-1] not in ".?!" else chunk
            piece = trim(self.chunk(chunk, seed * 100 + k))
            if len(piece) == 0:
                continue
            pieces.append(piece)
            if pause > 0:
                pieces.append(np.zeros(int(pause * SAMPLE_RATE), dtype=np.float32))
        if not pieces:
            return np.zeros(int(0.1 * SAMPLE_RATE), dtype=np.float32)
        out = np.concatenate(pieces)
        n = int(0.03 * SAMPLE_RATE)
        ramp = np.linspace(0, 1, n, dtype=np.float32)
        out[:n] *= ramp
        out[-n:] *= ramp[::-1]
        return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", action="append", help="line id(s) to render")
    parser.add_argument("--force", action="store_true", help="re-render even if hashes match")
    parser.add_argument("--threads", type=int, default=os.cpu_count() or 4)
    parser.add_argument("--cache", default=os.path.expanduser("~/.cache/stillwave/chatterbox_hazel"))
    parser.add_argument("--retry-failed", action="store_true", help="re-render cached takes that failed the check")
    parser.add_argument("--encode-only", action="store_true", help="skip rendering; encode cached takes")
    args = parser.parse_args()

    import numpy as np
    import soundfile as sf

    with open(SCRIPTS) as f:
        book = json.load(f)
    lines = [(mode, line) for mode, script in book["modes"].items()
             for segment in script["segments"] for line in segment["lines"]]
    with open(MANIFEST) as f:
        ref = {v["key"]: v for v in json.load(f)["voices"]}[REFERENCE_VOICE]["lines"]

    entry = dict(VOICE, lines={})
    if os.path.exists(OUT_MANIFEST):
        with open(OUT_MANIFEST) as f:
            entry["lines"] = json.load(f).get("lines", {})
    os.makedirs(VOICE_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(OUT_MANIFEST), exist_ok=True)
    os.makedirs(args.cache, exist_ok=True)

    def cache_paths(line):
        base = os.path.join(args.cache, f"{line['id']}_{fnv1a32(line['text'])}")
        return base + ".wav", base + ".json"

    def file_name(line):
        return f"{VOICE['key']}_{line['id'].replace('.', '_').replace('-', '_')}"

    # Phase 1: render (or reuse) one checked take per line.
    todo = []
    for mode, line in lines:
        if args.only and line["id"] not in args.only:
            continue
        wav, meta = cache_paths(line)
        done = os.path.exists(wav) and os.path.exists(meta)
        old = entry["lines"].get(line["id"])
        shipped = old and old["hash"] == fnv1a32(line["text"]) and \
            os.path.exists(os.path.join(VOICE_DIR, file_name(line) + ".m4a"))
        failed = False
        if done and args.retry_failed:
            with open(meta) as f:
                failed = not json.load(f)["ok"]
        if args.force or failed or not (done or shipped):
            todo.append((mode, line))

    t0 = time.time()
    if todo and not args.encode_only:
        from transformers import pipeline
        model = Chatterbox(args.threads)
        asr = pipeline("automatic-speech-recognition", model=WHISPER, device="cpu",
                       chunk_length_s=30)
        print(f"rendering {len(todo)} lines", flush=True)
        for i, (mode, line) in enumerate(todo):
            wav, meta = cache_paths(line)
            target = ref.get(line["id"], {}).get("duration")
            best = None
            tries = SHORT_RETRIES if max(len(c.split()) for c, _ in chunks(line["text"])) <= 2 else RETRIES
            for attempt in range(tries + 1):
                # Seed fixed per line (from its id), so a resumed run reproduces the same takes.
                seed = int(fnv1a32(line["id"]), 16) % 1_000_003 + attempt * 7919
                audio = model.render_line(line["text"], seed=seed)
                from scipy.signal import resample_poly
                heard = asr({"raw": resample_poly(audio, 2, 3).astype(np.float32),
                             "sampling_rate": 16000})["text"]
                err = wer(line["text"], heard)
                secs = len(audio) / SAMPLE_RATE
                ratio = secs / target if target else 1.0
                ok = err <= MAX_WER and MIN_RATIO <= ratio <= MAX_RATIO
                score = (not ok, round(err, 3), abs(math.log(max(ratio, 1e-3))))
                take = {"attempt": attempt, "seed": seed, "wer": round(err, 3), "ratio": round(ratio, 3),
                        "raw": round(secs, 3), "heard": heard.strip(), "ok": ok, "mode": mode}
                print(f"  {line['id']} try {attempt}: wer {err:.2f} ratio {ratio:.2f} "
                      f"{'ok' if ok else 'RETRY'}  [{heard.strip()}]", flush=True)
                if best is None or score < best[0]:
                    best = (score, audio, take)
                if ok:
                    break
            _, audio, take = best
            sf.write(wav, audio, SAMPLE_RATE)
            with open(meta, "w") as f:
                json.dump(take, f)
            print(f"[{i + 1}/{len(todo)}] {line['id']} {take['raw']:.1f}s wer {take['wer']} "
                  f"{'ok' if take['ok'] else 'FAILED'}  ({(time.time() - t0) / 60:.0f} min)", flush=True)

    # Phase 2: one tempo per mode so each mode's length lands near Willow's.
    modes = {}
    for mode, line in lines:
        wav, meta = cache_paths(line)
        if os.path.exists(meta):
            with open(meta) as f:
                raw = json.load(f)["raw"]
            m = modes.setdefault(mode, [0.0, 0.0])
            m[0] += raw
            m[1] += ref[line["id"]]["duration"]
    tempo = {mode: min(1.0, max(MIN_TEMPO, raw / willow)) for mode, (raw, willow) in modes.items()}

    # Phase 3: encode.
    report = []
    for mode, line in lines:
        wav, meta = cache_paths(line)
        if not os.path.exists(wav) or (args.only and line["id"] not in args.only):
            continue
        name = file_name(line)
        path = os.path.join(VOICE_DIR, name + ".m4a")
        encode(wav, path, tempo[mode])
        entry["lines"][line["id"]] = {"file": name, "duration": duration(path), "hash": fnv1a32(line["text"])}
        with open(meta) as f:
            take = json.load(f)
        ratio = entry["lines"][line["id"]]["duration"] / ref[line["id"]]["duration"]
        if not take["ok"] or not MIN_RATIO <= ratio <= MAX_RATIO:
            report.append(f"{line['id']}: wer {take['wer']}, {ratio:.2f}x Willow, heard [{take['heard']}]")

    valid = {line["id"] for _, line in lines}
    entry["lines"] = {k: v for k, v in entry["lines"].items() if k in valid}
    with open(OUT_MANIFEST, "w") as f:
        json.dump(entry, f, indent=1, sort_keys=True)
        f.write("\n")

    print("\nmode            tempo   hazel(s)  willow(s)")
    for mode in book["modes"]:
        ids = [l["id"] for m, l in lines if m == mode and l["id"] in entry["lines"]]
        t = sum(entry["lines"][i]["duration"] for i in ids)
        w = sum(ref[i]["duration"] for i in ids)
        print(f"{mode:15s} {tempo.get(mode, 1.0):.3f}  {t:8.1f}  {w:8.1f}  ({t / w:.2f}x)" if w else mode)
    print(f"\n{len(report)} lines fail the check:" if report else "\nall lines pass the check")
    for r in report:
        print("  " + r)
    size = sum(os.path.getsize(os.path.join(VOICE_DIR, v["file"] + ".m4a")) for v in entry["lines"].values())
    print(f"{len(entry['lines'])} files, {size / 1e6:.1f} MB; render time {(time.time() - t0) / 60:.0f} min")


if __name__ == "__main__":
    sys.exit(main())
