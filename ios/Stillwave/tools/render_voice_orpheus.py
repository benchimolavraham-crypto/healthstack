#!/usr/bin/env python3
"""Render Stillwave's guided scripts in the Orpheus "tara" voice (Premium), fully offline.

Orpheus 3B 0.1 ft (Canopy Labs, fine-tuned from Llama 3.2 3B) predicts SNAC audio codes from
text. This uses the public Q4_K_M GGUF conversion through llama-cpp-python and decodes the codes
with the SNAC 24 kHz decoder. The model only runs on this build machine; the app ships the
resulting audio files and never needs the network.

Settings (same as the round-2 sample the owner picked, tools/voice_samples/round2/orpheus_tara.mp3):
    model   isaiahbjork/orpheus-3b-0.1-ft-Q4_K_M-GGUF  (orpheus-3b-0.1-ft-q4_k_m.gguf)
    decoder hubertsiuzdak/snac_24khz                    (MIT)
    prompt  "<|audio|>tara: {text}<|eot_id|>"
    sampling temperature 0.6, top_p 0.9, repeat_penalty 1.1

Licence: the Orpheus weights are tagged Apache-2.0 but are a Llama 3.2 derivative, so the Llama
3.2 Community Licence applies too ("Built with Llama" notice, licence copy, acceptable-use policy).

Setup (Linux, CPU only; a 4-core machine renders about 8-10x slower than real time):
    apt-get install -y ffmpeg
    python3.12 -m venv venv && . venv/bin/activate
    pip install torch snac soundfile numpy scipy transformers huggingface_hub
    CMAKE_ARGS="-DGGML_NATIVE=ON" pip install llama-cpp-python      # builds llama.cpp
    export HF_HUB_DISABLE_XET=1                                    # plain HTTPS downloads

Run from ios/Stillwave (it takes a couple of hours; it can be stopped and re-run at any time):
    python tools/render_voice_orpheus.py
    python tools/render_voice_orpheus.py --only sleep.arrive.00 --force   # spot-check one line

Conventions follow tools/render_voice.py: lines come from Stillwave/Resources/Scripts.json; each
line is split on "..." and every chunk is rendered on its own with an explicit 0.55 s silence
between chunks (Orpheus would otherwise pick its own pauses); trim(), 30 ms fades and the same
ffmpeg encode chain (highpass 70 Hz, loudnorm I=-19, 24 kHz mono AAC 40 kbps, faststart).

Quality check: every rendered line is transcribed with Whisper base.en (openai/whisper-base.en via
transformers) and compared word by word with the script. A line is re-rendered with a different
seed (up to 4 more times, keeping the best take) if the word error rate is above 0.15, or its length
is under 0.5x or over 1.8x the same line in the "willow" voice.

Pacing: after all lines are rendered, each mode gets one ffmpeg atempo factor, judged against the
mode's total length in Willow. A mode that reads faster than Willow is slowed to match (never below
0.88). A mode more than 15% longer than Willow's is sped up just enough to land at 15% (never above
1.15). Sleep is then slowed further if needed so it stays the slowest mode in words per second.
In practice Tara reads a little slower than Willow, so the faster modes get a gentle speed-up.

Output:
    Stillwave/Resources/Voices/tara_<line id with . and - as _>.m4a
    tools/voice_manifests/tara.json  (one VoiceManifest.json "voices" entry; merge it by hand)

Resumable: un-encoded takes are cached (default ~/.cache/stillwave/orpheus_tara, keyed by line id
and text hash), and a line whose m4a and manifest hash already match is not rendered again.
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
OUT_MANIFEST = os.path.join(ROOT, "tools", "voice_manifests", "tara.json")
SAMPLE_RATE = 24000

VOICE = {"key": "tara", "name": "Tara", "detail": "breathy, close", "premium": True}
REFERENCE_VOICE = "willow"
GGUF_REPO = "isaiahbjork/orpheus-3b-0.1-ft-Q4_K_M-GGUF"
GGUF_FILE = "orpheus-3b-0.1-ft-q4_k_m.gguf"
SNAC_REPO = "hubertsiuzdak/snac_24khz"
WHISPER = "openai/whisper-base.en"
TEMPERATURE, TOP_P, REPEAT_PENALTY = 0.6, 0.9, 1.1

ELLIPSIS_PAUSE = 0.55     # seconds of silence for "..."
MIN_TEMPO = 0.88          # never slow speech more than this
MAX_TEMPO = 1.15          # never speed speech up more than this
MAX_LONGER = 1.15         # a mode may run up to this much longer than Willow's
MAX_WER = 0.15
MIN_RATIO, MAX_RATIO = 0.5, 1.8
RETRIES = 4

AUDIO_BASE = 128256       # token id of <custom_token_0>
END_OF_SPEECH = AUDIO_BASE + 2
EOS_IDS = {128009, END_OF_SPEECH}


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


def words(text):
    text = text.lower().replace("’", "'").replace("-", " ")
    text = re.sub(r"[^a-z0-9' ]+", " ", text)
    out = [w.strip("'") for w in text.split() if w.strip("'")]
    # Whisper writes numbers as digits ("Ten" -> "10").
    return [NUMBERS.get(w, w) for w in out]


NUMBERS = dict(enumerate("zero one two three four five six seven eight nine ten eleven twelve "
                         "thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty".split()))
NUMBERS = {str(k): v for k, v in NUMBERS.items()}


def merge_compounds(ws, vocab):
    out = []
    for w in ws:
        if out and out[-1] + w in vocab and out[-1] not in vocab:
            out[-1] += w
        else:
            out.append(w)
    return out


def wer(ref, hyp):
    r, h = words(ref), words(hyp)
    # "Goodnight" vs "good night": merge split compounds on either side before comparing.
    h, r = merge_compounds(h, set(r)), merge_compounds(r, set(h))
    if not r:
        return 0.0
    prev = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        cur = [i] + [0] * len(h)
        for j in range(1, len(h) + 1):
            cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (r[i - 1] != h[j - 1]))
        prev = cur
    return prev[-1] / len(r)


class Orpheus:
    def __init__(self, threads):
        from huggingface_hub import hf_hub_download
        from llama_cpp import Llama
        from snac import SNAC
        self.llm = Llama(model_path=hf_hub_download(GGUF_REPO, GGUF_FILE), n_ctx=4096,
                         n_threads=threads, n_batch=512, verbose=False)
        self.snac = SNAC.from_pretrained(SNAC_REPO).eval()

    def tokens(self, text, seed):
        prompt = f"<|audio|>{VOICE['key']}: {text}<|eot_id|>"
        toks = self.llm.tokenize(prompt.encode("utf-8"), add_bos=True, special=True)
        # Generous cap (about 3x a normal reading) so a runaway take can't loop forever.
        cap = 400 + 120 * len(text.split())
        self.llm.reset()
        self.llm.set_seed(seed)
        out = []
        for tok in self.llm.generate(toks, temp=TEMPERATURE, top_p=TOP_P, top_k=0,
                                     repeat_penalty=REPEAT_PENALTY, reset=True):
            if tok in EOS_IDS or len(out) >= cap:
                break
            out.append(tok)
        return out

    def decode(self, toks):
        import numpy as np
        import torch
        codes = []
        for tok in toks:
            n = tok - AUDIO_BASE - 10
            if n < 0:
                continue  # start-of-speech and other control tokens
            code = n - (len(codes) % 7) * 4096
            if 0 <= code < 4096:
                codes.append(code)
        frames = len(codes) // 7
        if frames == 0:
            return np.zeros(0, dtype=np.float32)
        c = np.array(codes[: frames * 7]).reshape(frames, 7)
        l0 = torch.tensor(c[:, 0]).unsqueeze(0)
        l1 = torch.tensor(c[:, [1, 4]].reshape(-1)).unsqueeze(0)
        l2 = torch.tensor(c[:, [2, 3, 5, 6]].reshape(-1)).unsqueeze(0)
        with torch.inference_mode():
            audio = self.snac.decode([l0, l1, l2])
        return audio.squeeze().numpy().astype(np.float32)

    def render_line(self, text, seed):
        import numpy as np
        pieces = []
        for k, (chunk, pause) in enumerate(chunks(text)):
            piece = trim(self.decode(self.tokens(chunk, seed * 100 + k)))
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
    parser.add_argument("--cache", default=os.path.expanduser("~/.cache/stillwave/orpheus_tara"))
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
        if args.force or not (done or shipped):
            todo.append((mode, line))

    t0 = time.time()
    if todo:
        from transformers import pipeline
        model = Orpheus(args.threads)
        asr = pipeline("automatic-speech-recognition", model=WHISPER, device="cpu",
                       chunk_length_s=30)
        print(f"rendering {len(todo)} lines", flush=True)
        for i, (mode, line) in enumerate(todo):
            wav, meta = cache_paths(line)
            target = ref.get(line["id"], {}).get("duration")
            best = None
            for attempt in range(RETRIES + 1):
                audio = model.render_line(line["text"], seed=1 + attempt * 7919 + i)
                from scipy.signal import resample_poly
                heard = asr({"raw": resample_poly(audio, 2, 3).astype(np.float32),
                             "sampling_rate": 16000})["text"]
                err = wer(line["text"], heard)
                secs = len(audio) / SAMPLE_RATE
                ratio = secs / target if target else 1.0
                ok = err <= MAX_WER and MIN_RATIO <= ratio <= MAX_RATIO
                score = (not ok, round(err, 3), abs(math.log(max(ratio, 1e-3))))
                take = {"attempt": attempt, "wer": round(err, 3), "ratio": round(ratio, 3),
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
    modes, n_words = {}, {}
    for mode, line in lines:
        wav, meta = cache_paths(line)
        if os.path.exists(meta):
            with open(meta) as f:
                raw = json.load(f)["raw"]
            m = modes.setdefault(mode, [0.0, 0.0])
            m[0] += raw
            m[1] += ref[line["id"]]["duration"]
            n_words[mode] = n_words.get(mode, 0) + len(line["text"].split())
    # Faster than Willow: slow down to match (never below MIN_TEMPO). More than MAX_LONGER
    # slower than Willow: speed up just enough to land at MAX_LONGER (never above MAX_TEMPO).
    tempo = {}
    for mode, (raw, willow) in modes.items():
        ratio = raw / willow
        tempo[mode] = max(MIN_TEMPO, ratio) if ratio < 1 else min(MAX_TEMPO, max(1.0, ratio / MAX_LONGER))
    # Sleep must stay the slowest mode (fewest words per second).
    rate = {mode: n_words[mode] * tempo[mode] / modes[mode][0] for mode in modes}
    if "sleep" in rate and len(rate) > 1:
        slowest_other = min(r for m, r in rate.items() if m != "sleep")
        if rate["sleep"] >= slowest_other:
            tempo["sleep"] = max(MIN_TEMPO, tempo["sleep"] * slowest_other / rate["sleep"] * 0.97)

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
        # Re-score the saved transcript, so a fix to the word check needs no re-render.
        take["wer"] = round(wer(line["text"], take["heard"]), 3)
        take["ok"] = take["wer"] <= MAX_WER
        ratio = entry["lines"][line["id"]]["duration"] / ref[line["id"]]["duration"]
        if not take["ok"] or not MIN_RATIO <= ratio <= MAX_RATIO:
            report.append(f"{line['id']}: wer {take['wer']}, {ratio:.2f}x Willow, heard [{take['heard']}]")

    valid = {line["id"] for _, line in lines}
    entry["lines"] = {k: v for k, v in entry["lines"].items() if k in valid}
    with open(OUT_MANIFEST, "w") as f:
        json.dump(entry, f, indent=1, sort_keys=True)
        f.write("\n")

    print("\nmode            tempo   tara(s)  willow(s)")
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
