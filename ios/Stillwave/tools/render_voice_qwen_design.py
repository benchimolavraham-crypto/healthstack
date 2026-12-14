#!/usr/bin/env python3
"""Render Stillwave's guided scripts in the "Maya" voice (Premium), fully offline.

Maya is the voice Qwen3-TTS VoiceDesign invented for the round-2 sample the owner picked,
tools/voice_samples/round2/qwen3tts_voicedesign.mp3 (design description in that folder's
README). It is a synthetic voice, not a recording or clone of a real person.

VoiceDesign output changes from run to run, so designing every line anew would give a slightly
different woman each time. Instead this script follows Qwen's documented "design, then reuse"
workflow: the designed sample clip (and its transcript) is the reference prompt for the
Qwen3-TTS Base model's voice-clone mode (in-context mode: the clip's speech codes plus its
speaker embedding), so every line continues in the same voice and the same calm, slow delivery.

Settings:
    model     Qwen/Qwen3-TTS-12Hz-1.7B-Base  (Apache-2.0), float32 on CPU
    reference tools/voice_samples/round2/qwen3tts_voicedesign.mp3 + REF_TEXT below (ICL mode)
    language  "English"
    sampling  the model's generation_config defaults (temperature 0.9, top_k 50, rep. penalty 1.05)

Setup (Linux, CPU only; a 4-core machine renders about 7x slower than real time):
    apt-get install -y ffmpeg
    python3.12 -m venv venv && . venv/bin/activate
    pip install torch qwen-tts soundfile numpy scipy transformers huggingface_hub
    export HF_HUB_DISABLE_XET=1          # plain HTTPS downloads
    (qwen-tts warns that SoX and flash-attn are missing; neither is needed on CPU.)

Run from ios/Stillwave (it takes a few hours; it can be stopped and re-run at any time):
    python tools/render_voice_qwen_design.py
    python tools/render_voice_qwen_design.py --only sleep.arrive.00 --force   # spot-check one line
    python tools/render_voice_qwen_design.py --encode-only   # re-encode cached takes, no rendering

Conventions follow tools/render_voice.py: lines come from Stillwave/Resources/Scripts.json; each
line is split on "..." and every chunk is rendered on its own with an explicit 0.55 s silence
between chunks; trim(), 30 ms fades and the same ffmpeg encode chain (highpass 70 Hz,
loudnorm I=-19, 24 kHz mono AAC 40 kbps, faststart).

Quality check: every rendered line is transcribed with Whisper base.en and compared word by word
with the script. A line is re-rendered with a different seed (up to 4 more times, keeping the best
take) if the word error rate is above 0.15, or its length is under 0.5x or over 1.8x the same line
in the "willow" voice. The cosine similarity between each take's speaker embedding and the
reference clip's is logged and breaks ties, favouring takes that sound most like the sample.

Pacing: after rendering, each mode gets one ffmpeg atempo factor (never below 0.85) so its total
length lands close to Willow's for that mode, keeping sleep the slowest.

Output:
    Stillwave/Resources/Voices/maya_<line id with . and - as _>.m4a
    tools/voice_manifests/maya.json  (one VoiceManifest.json "voices" entry; merge it by hand)

Resumable: un-encoded takes are cached (default ~/.cache/stillwave/qwen_maya, keyed by line id
and text hash), and a line whose m4a and manifest hash already match is not rendered again.
"""
import argparse
import json
import math
import os
import re
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "Stillwave", "Resources")
SCRIPTS = os.path.join(RESOURCES, "Scripts.json")
VOICE_DIR = os.path.join(RESOURCES, "Voices")
MANIFEST = os.path.join(RESOURCES, "VoiceManifest.json")
OUT_MANIFEST = os.path.join(ROOT, "tools", "voice_manifests", "maya.json")
REF_CLIP = os.path.join(ROOT, "tools", "voice_samples", "round2", "qwen3tts_voicedesign.mp3")
REF_TEXT = ("Let yourself rest here... there's nothing you need to do. And with each breath out... "
            "you can let your body grow a little heavier... a little softer.")
SAMPLE_RATE = 24000

VOICE = {"key": "maya", "name": "Maya", "detail": "warm, American", "premium": True}
REFERENCE_VOICE = "willow"
MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-Base"
WHISPER = "openai/whisper-base.en"

ELLIPSIS_PAUSE = 0.55     # seconds of silence for "..."
MIN_TEMPO = 0.85          # never slow speech more than this
MAX_WER = 0.15
MIN_RATIO, MAX_RATIO = 0.5, 1.8
RETRIES = 4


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


def load_audio(path):
    import numpy as np
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(SAMPLE_RATE),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


NUMBERS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
           "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen",
           "nineteen", "twenty"]


def words(text):
    # Whisper writes counted numbers as digits ("10. Letting go.") and may split "goodnight";
    # normalise both so the check compares what was said, not how it was spelled.
    text = text.lower().replace("’", "'").replace("-", " ")
    text = re.sub(r"\b(\d+)\b", lambda m: NUMBERS[int(m.group(1))] if int(m.group(1)) < len(NUMBERS) else m.group(1), text)
    text = re.sub(r"\bgood night\b", "goodnight", text)
    text = re.sub(r"[^a-z0-9' ]+", " ", text)
    return [w.strip("'") for w in text.split() if w.strip("'")]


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


class Maya:
    def __init__(self, threads):
        import torch
        from qwen_tts import Qwen3TTSModel
        torch.set_num_threads(threads)
        self.torch = torch
        self.tts = Qwen3TTSModel.from_pretrained(MODEL, device_map="cpu", dtype=torch.float32)
        ref = load_audio(REF_CLIP)
        self.prompt = self.tts.create_voice_clone_prompt(ref_audio=(ref, SAMPLE_RATE), ref_text=REF_TEXT)
        self.ref_emb = self.embedding(ref)

    def embedding(self, audio):
        with self.torch.inference_mode():
            e = self.tts.model.extract_speaker_embedding(audio=audio.astype("float32"), sr=SAMPLE_RATE)
        return e.float().flatten()

    def similarity(self, audio):
        e = self.embedding(audio)
        return float(self.torch.nn.functional.cosine_similarity(e, self.ref_emb, dim=0))

    def chunk(self, text, seed):
        import numpy as np
        self.torch.manual_seed(seed)
        # 12 codec frames per second; a generous cap so a runaway take can't loop for minutes.
        cap = 60 + 30 * len(text.split())
        wavs, sr = self.tts.generate_voice_clone(text=text, language="English",
                                                 voice_clone_prompt=self.prompt, max_new_tokens=cap)
        assert sr == SAMPLE_RATE, sr
        return np.asarray(wavs[0], dtype=np.float32)

    def render_line(self, text, seed):
        import numpy as np
        pieces = []
        for k, (chunk, pause) in enumerate(chunks(text)):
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
    parser.add_argument("--encode-only", action="store_true", help="only encode takes already cached")
    parser.add_argument("--threads", type=int, default=os.cpu_count() or 4)
    parser.add_argument("--cache", default=os.path.expanduser("~/.cache/stillwave/qwen_maya"))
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
        if args.encode_only or (args.only and line["id"] not in args.only):
            continue
        wav, meta = cache_paths(line)
        done = os.path.exists(wav) and os.path.exists(meta)
        old = entry["lines"].get(line["id"])
        shipped = old and old["hash"] == fnv1a32(line["text"]) and \
            os.path.exists(os.path.join(VOICE_DIR, file_name(line) + ".m4a"))
        if args.force or not (done or shipped):
            todo.append((mode, line))

    t0 = time.time()
    if todo:
        from scipy.signal import resample_poly
        from transformers import pipeline
        model = Maya(args.threads)
        asr = pipeline("automatic-speech-recognition", model=WHISPER, device="cpu", chunk_length_s=30)
        print(f"rendering {len(todo)} lines", flush=True)
        for i, (mode, line) in enumerate(todo):
            wav, meta = cache_paths(line)
            target = ref.get(line["id"], {}).get("duration")
            best = None
            for attempt in range(RETRIES + 1):
                audio = model.render_line(line["text"], seed=1 + attempt * 7919 + i)
                heard = asr({"raw": resample_poly(audio, 2, 3).astype(np.float32),
                             "sampling_rate": 16000})["text"]
                err = wer(line["text"], heard)
                secs = len(audio) / SAMPLE_RATE
                ratio = secs / target if target else 1.0
                sim = model.similarity(audio)
                ok = err <= MAX_WER and MIN_RATIO <= ratio <= MAX_RATIO
                score = (not ok, round(err, 2), -round(sim, 2), abs(math.log(max(ratio, 1e-3))))
                take = {"attempt": attempt, "wer": round(err, 3), "ratio": round(ratio, 3), "sim": round(sim, 3),
                        "raw": round(secs, 3), "heard": heard.strip(), "ok": ok, "mode": mode}
                print(f"  {line['id']} try {attempt}: wer {err:.2f} ratio {ratio:.2f} sim {sim:.2f} "
                      f"{'ok' if ok else 'RETRY'}  [{heard.strip()}]", flush=True)
                if best is None or score < best[0]:
                    best = (score, audio, take)
                if ok:
                    break
            _, audio, take = best
            sf.write(wav, audio, SAMPLE_RATE)
            with open(meta, "w") as f:
                json.dump(take, f)
            print(f"[{i + 1}/{len(todo)}] {line['id']} {take['raw']:.1f}s wer {take['wer']} sim {take['sim']} "
                  f"{'ok' if take['ok'] else 'FAILED'}  ({(time.time() - t0) / 60:.0f} min)", flush=True)

    # Phase 2: one tempo per mode (rounded, so checkpoints don't re-encode for tiny changes)
    # so each mode's length lands near Willow's.
    modes = {}
    for mode, line in lines:
        wav, meta = cache_paths(line)
        if os.path.exists(meta):
            with open(meta) as f:
                raw = json.load(f)["raw"]
            m = modes.setdefault(mode, [0.0, 0.0])
            m[0] += raw
            m[1] += ref[line["id"]]["duration"]
    tempo = {mode: round(min(1.0, max(MIN_TEMPO, raw / willow)), 2) for mode, (raw, willow) in modes.items()}

    # Phase 3: encode (skipping files already encoded from the same take at the same tempo).
    encoded_log = os.path.join(args.cache, "encoded.json")
    encoded = {}
    if os.path.exists(encoded_log):
        with open(encoded_log) as f:
            encoded = json.load(f)
    report = []
    for mode, line in lines:
        wav, meta = cache_paths(line)
        if not os.path.exists(meta) or (args.only and line["id"] not in args.only):
            continue
        name = file_name(line)
        path = os.path.join(VOICE_DIR, name + ".m4a")
        h = fnv1a32(line["text"])
        stamp = f"{h}:{os.path.getmtime(wav):.0f}:{tempo[mode]:.2f}"
        if encoded.get(line["id"]) != stamp or not os.path.exists(path) or line["id"] not in entry["lines"]:
            encode(wav, path, tempo[mode])
            entry["lines"][line["id"]] = {"file": name, "duration": duration(path), "hash": h}
            encoded[line["id"]] = stamp
        with open(meta) as f:
            take = json.load(f)
        # Re-score the stored transcript, so a normaliser fix applies without re-rendering.
        take["wer"] = round(wer(line["text"], take["heard"]), 3)
        take["ok"] = take["wer"] <= MAX_WER and MIN_RATIO <= take["ratio"] <= MAX_RATIO
        ratio = entry["lines"][line["id"]]["duration"] / ref[line["id"]]["duration"]
        if not take["ok"] or not MIN_RATIO <= ratio <= MAX_RATIO:
            report.append(f"{line['id']}: wer {take['wer']}, {ratio:.2f}x Willow, heard [{take['heard']}]")
    with open(encoded_log, "w") as f:
        json.dump(encoded, f)

    valid = {line["id"] for _, line in lines}
    entry["lines"] = {k: v for k, v in entry["lines"].items() if k in valid}
    with open(OUT_MANIFEST, "w") as f:
        json.dump(entry, f, indent=1, sort_keys=True)
        f.write("\n")

    print("\nmode            tempo   maya(s)  willow(s)")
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
