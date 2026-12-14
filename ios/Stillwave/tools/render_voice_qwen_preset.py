#!/usr/bin/env python3
"""Render Stillwave's guided scripts in the Qwen3-TTS "Sohee" preset voice (Premium), offline.

Qwen3-TTS-12Hz-1.7B-CustomVoice (Alibaba Qwen, Apache-2.0 weights) is a 1.7B-parameter neural TTS
model with built-in preset speakers that also accepts a style instruction. It runs only on this
build machine; the app ships the resulting audio files. No voice cloning is involved.

This follows tools/render_voice.py (the Kokoro renderer) exactly where it can: the same
Scripts.json lines, the same "..." handling (each chunk rendered separately, with an explicit
0.55 s silence between chunks), the same trim(), 30 ms fades, ffmpeg encode chain, file naming
and FNV-1a hash. Like tools/render_voice_ming.py it also:

* adjusts the pace of each spoken chunk with ffmpeg atempo (MODE_TEMPO, kept within 0.85-1.2)
  so each mode's total lands nearer Willow's; the explicit pauses are not stretched. Sohee with
  this instruction reads slower than Willow, so sleep keeps its natural pace and the other modes
  are sped up slightly. Each take's raw chunks are cached in --work, so after changing
  MODE_TEMPO, re-running with --force rebuilds every line without synthesising again;
* checks every line: Whisper base.en transcribes the encoded file and the normalised words are
  compared with the script. A line fails when its word error rate is above 0.15 or its duration
  is under 0.5x or over 1.8x Willow's for the same line; failed lines are re-rendered with a
  different seed (up to 4 retries) and the best take is kept;
* writes its manifest entry to tools/voice_manifests/sohee.json, not VoiceManifest.json,
  which is merged separately.

Settings (the same as tools/voice_samples/round2/qwen3tts_sohee.mp3, which was picked):
    speaker "Sohee", language "English", instruction INSTRUCT below, the model's default
    sampling settings from generation_config.json, float32 on CPU. Each line uses a fixed seed
    (BASE_SEED, then + 7919 per retry), so a rerun reproduces the same take.

Setup (Linux, CPU only; Python 3.12):
    python3.12 -m venv venv && . venv/bin/activate
    pip install qwen-tts soundfile inflect          # pulls torch, torchaudio, transformers
    HF_HUB_DISABLE_XET=1 hf download Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice --local-dir qwen3-tts-cv
    apt-get install -y ffmpeg

Run from ios/Stillwave:
    python tools/render_voice_qwen_preset.py --model /path/qwen3-tts-cv
    python tools/render_voice_qwen_preset.py --model ... --only sleep.arrive.00   # spot-check

It is resumable: lines whose text hash already matches sohee.json (and whose file exists) are
skipped. A full render takes a few hours on a 4-core CPU.
"""
import os
os.environ.setdefault("TQDM_DISABLE", "1")
import argparse
import json
import random
import re
import shutil
import subprocess
import sys
import tempfile
import time
import warnings

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "Stillwave", "Resources")
SCRIPTS = os.path.join(RESOURCES, "Scripts.json")
VOICE_DIR = os.path.join(RESOURCES, "Voices")
MANIFEST = os.path.join(RESOURCES, "VoiceManifest.json")   # read only (Willow durations)
OUT_MANIFEST = os.path.join(ROOT, "tools", "voice_manifests", "sohee.json")
SAMPLE_RATE = 24000

VOICE = {"key": "sohee", "name": "Sohee", "detail": "gentle, light accent", "premium": True,
         "speaker": "Sohee", "language": "English"}
INSTRUCT = ("Soft, slow, calm, warm and gentle, like a meditation guide speaking close to the "
            "microphone. Unhurried pace with relaxed pauses.")

# atempo per mode. Sohee with this instruction reads slower than Willow, so the faster modes are
# sped up a little (never past MAX_TEMPO, to keep the voice relaxed); sleep keeps its natural pace.
MODE_TEMPO = {"sleep": 1.08, "deepRelaxation": 1.2, "meditate": 1.2, "stressRelief": 1.2, "focus": 1.2}

# What the model is given instead of the script text, for lines it misreads. The manifest hash is
# still the hash of the script text. A lone "Five..." comes out as "Bye" with most seeds.
SPOKEN = {"Five...": "five..."}
MIN_TEMPO = 0.85
MAX_TEMPO = 1.2
ELLIPSIS_PAUSE = 0.55     # seconds of silence for "..."

BASE_SEED = 1234
MAX_RETRIES = 4
MAX_WER = 0.15
DUR_RANGE = (0.5, 1.8)    # allowed duration relative to Willow's line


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


def stretch(audio, tempo):
    """Change a mono float32 clip's pace with ffmpeg atempo (pitch preserved)."""
    import numpy as np
    tempo = min(MAX_TEMPO, max(MIN_TEMPO, tempo))
    if abs(tempo - 1.0) < 1e-3:
        return audio
    out = subprocess.run([
        "ffmpeg", "-loglevel", "error", "-f", "f32le", "-ar", str(SAMPLE_RATE), "-ac", "1", "-i", "pipe:0",
        "-af", f"atempo={tempo:.4f}", "-f", "f32le", "-ar", str(SAMPLE_RATE), "-ac", "1", "pipe:1",
    ], input=audio.astype(np.float32).tobytes(), capture_output=True, check=True)
    return np.frombuffer(out.stdout, dtype=np.float32).copy()


def seed_everything(seed):
    import numpy as np
    import torch
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)


def synth(tts, text):
    """One chunk through Qwen3-TTS, returned as float32 mono at SAMPLE_RATE."""
    import numpy as np
    import torch
    import torchaudio.functional as AF
    wavs, sr = tts.generate_custom_voice(text=text, speaker=VOICE["speaker"], language=VOICE["language"],
                                         instruct=INSTRUCT)
    wav = torch.from_numpy(np.asarray(wavs[0], dtype=np.float32)).reshape(-1)
    if sr != SAMPLE_RATE:
        wav = AF.resample(wav, sr, SAMPLE_RATE)
    return wav.numpy().astype(np.float32)


def render_chunks(tts, text, seed):
    """Synthesise each "..." chunk (trimmed, not yet tempo-adjusted). Returns [(audio, pause_after)]."""
    seed_everything(seed)
    out = [(trim(synth(tts, chunk)), pause) for chunk, pause in chunks(text)]
    if not out:
        raise RuntimeError(f"no audio for: {text!r}")
    return out


def assemble(pieces, tempo):
    """Apply atempo to each spoken chunk, insert the explicit pauses, and fade the ends."""
    import numpy as np
    parts = []
    for audio, pause in pieces:
        parts.append(stretch(audio, tempo))
        if pause > 0:
            parts.append(np.zeros(int(pause * SAMPLE_RATE), dtype=np.float32))
    out = np.concatenate(parts)
    # 30 ms fade in/out to avoid clicks.
    n = int(0.03 * SAMPLE_RATE)
    ramp = np.linspace(0, 1, n, dtype=np.float32)
    out[:n] *= ramp
    out[-n:] *= ramp[::-1]
    return out


def save_pieces(path, pieces):
    import numpy as np
    np.savez(path, pauses=np.array([p for _, p in pieces]), **{f"c{i}": a for i, (a, _) in enumerate(pieces)})


def load_pieces(path):
    import numpy as np
    z = np.load(path)
    return [(z[f"c{i}"], float(p)) for i, p in enumerate(z["pauses"])]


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


def words(text):
    # Whisper writes numbers as digits ("Eight..." -> "8."); spell them out before comparing.
    text = re.sub(r"\d+", lambda m: " " + _num_words(m.group()) + " ", text)
    text = text.lower().replace("’", "'").replace("-", " ").replace("good night", "goodnight")
    text = re.sub(r"[^a-z0-9' ]+", " ", text).replace("'", "")
    return text.split()


def _num_words(digits):
    import inflect
    return inflect.engine().number_to_words(digits, andword="")


def wer(ref, hyp):
    r, h = words(ref), words(hyp)
    if not r:
        return 0.0 if not h else 1.0
    d = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        prev, d[0] = d[0], i
        for j in range(1, len(h) + 1):
            cur = d[j]
            d[j] = min(d[j] + 1, d[j - 1] + 1, prev + (r[i - 1] != h[j - 1]))
            prev = cur
    return d[len(h)] / len(r)


def load_model(model_path, threads):
    import torch
    from qwen_tts import Qwen3TTSModel
    torch.set_num_threads(threads)
    tts = Qwen3TTSModel.from_pretrained(model_path, device_map="cpu", dtype=torch.float32)
    speakers = [s.lower() for s in (tts.get_supported_speakers() or [])]
    if VOICE["speaker"].lower() not in speakers:
        raise SystemExit(f"speaker {VOICE['speaker']} not in {speakers}")
    return tts


def load_asr():
    """Whisper base.en (Hugging Face weights, openai/whisper-base.en) through transformers."""
    import numpy as np
    import torch
    from transformers import WhisperForConditionalGeneration, WhisperProcessor
    proc = WhisperProcessor.from_pretrained("openai/whisper-base.en")
    model = WhisperForConditionalGeneration.from_pretrained("openai/whisper-base.en").eval()

    def transcribe(path):
        pcm = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "1",
                              "-ar", "16000", "pipe:1"], capture_output=True, check=True).stdout
        audio = np.frombuffer(pcm, dtype=np.float32)
        feats = proc(audio, sampling_rate=16000, return_tensors="pt").input_features
        with torch.inference_mode():
            ids = model.generate(feats, num_beams=1, max_new_tokens=220)
        return proc.batch_decode(ids, skip_special_tokens=True)[0].strip()
    return transcribe


def main():
    warnings.filterwarnings("ignore")
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", required=True, help="local Qwen3-TTS-12Hz-1.7B-CustomVoice snapshot")
    parser.add_argument("--only", action="append", help="line id(s) to render")
    parser.add_argument("--force", action="store_true",
                        help="rebuild even if hashes match (reuses cached takes in --work; use after changing MODE_TEMPO)")
    parser.add_argument("--threads", type=int, default=4)
    parser.add_argument("--tempo", type=float, help="override MODE_TEMPO for every mode (pacing tests)")
    parser.add_argument("--work", default=os.path.join(tempfile.gettempdir(), "sohee_takes"),
                        help="scratch folder for candidate takes and qc.json")
    parser.add_argument("--checkpoint-minutes", type=float, default=0,
                        help="if set, git commit + push rendered files this often")
    args = parser.parse_args()

    import soundfile as sf

    with open(SCRIPTS) as f:
        book = json.load(f)
    lines = [(mode, line) for mode, script in book["modes"].items()
             for segment in script["segments"] for line in segment["lines"]]
    with open(MANIFEST) as f:
        willow = next(v for v in json.load(f)["voices"] if v["key"] == "willow")["lines"]

    entry = {"lines": {}}
    if os.path.exists(OUT_MANIFEST):
        with open(OUT_MANIFEST) as f:
            entry = json.load(f)
    entry.update({k: VOICE[k] for k in ("key", "name", "detail", "premium")})
    os.makedirs(VOICE_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(OUT_MANIFEST), exist_ok=True)
    os.makedirs(args.work, exist_ok=True)
    qc_path = os.path.join(args.work, "qc.json")
    qc = json.load(open(qc_path)) if os.path.exists(qc_path) else {}

    def save():
        with open(OUT_MANIFEST, "w") as f:
            json.dump(entry, f, indent=1, sort_keys=True)
            f.write("\n")
        with open(qc_path, "w") as f:
            json.dump(qc, f, indent=1, sort_keys=True)

    def checkpoint():
        files = [os.path.join(VOICE_DIR, v["file"] + ".m4a") for v in entry["lines"].values()]
        subprocess.run(["git", "add", OUT_MANIFEST, os.path.abspath(__file__), *files], cwd=ROOT, check=False)
        n = len(entry["lines"])
        if subprocess.run(["git", "diff", "--cached", "--quiet"], cwd=ROOT).returncode == 0:
            return
        subprocess.run(["git", "commit", "-q", "-m", f"Sohee voice: checkpoint, {n} of {len(lines)} lines rendered",
                        "-m", "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n"
                              "Claude-Session: https://claude.ai/code/session_017RfL2BiSRHMEx3sRqoXocz"],
                       cwd=ROOT, check=False)
        for attempt in range(4):
            if subprocess.run(["git", "pull", "-q", "--rebase"], cwd=ROOT).returncode == 0 and \
               subprocess.run(["git", "push", "-q", "origin", "HEAD"], cwd=ROOT).returncode == 0:
                print(f"checkpoint pushed ({n} lines)", flush=True)
                return
            time.sleep(5 * 2 ** attempt)
        print("checkpoint push failed; will retry next time", flush=True)

    started = time.time()
    last_checkpoint = started
    tts = None   # loaded on first use, so a pacing-only rebuild from cached takes never loads it
    asr = load_asr()

    rendered = 0
    for mode, line in lines:
        if args.only and line["id"] not in args.only:
            continue
        h = fnv1a32(line["text"])
        name = f"{VOICE['key']}_{line['id'].replace('.', '_').replace('-', '_')}"
        path = os.path.join(VOICE_DIR, name + ".m4a")
        old = entry["lines"].get(line["id"])
        if not args.force and old and old["hash"] == h and os.path.exists(path):
            continue
        ref = willow[line["id"]]["duration"]
        best = None
        t0 = time.time()
        for attempt in range(MAX_RETRIES + 1):
            seed = BASE_SEED + attempt * 7919
            # Raw (pre-tempo) chunks are cached per text hash and seed, so changing MODE_TEMPO and
            # re-running with --force rebuilds every line without synthesising again.
            spoken = SPOKEN.get(line["text"], line["text"])
            cache = os.path.join(args.work, f"{name}_{fnv1a32(spoken)}_{seed}.npz")
            if os.path.exists(cache):
                pieces = load_pieces(cache)
            else:
                if tts is None:
                    tts = load_model(args.model, args.threads)
                    print(f"model loaded ({time.time() - started:.0f}s)", flush=True)
                pieces = render_chunks(tts, spoken, seed)
                save_pieces(cache, pieces)
            audio = assemble(pieces, args.tempo or MODE_TEMPO.get(mode, 1.0))
            take = os.path.join(args.work, f"{name}_{attempt}.m4a")
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
                sf.write(tmp.name, audio, SAMPLE_RATE)
                encode(tmp.name, take)
                os.unlink(tmp.name)
            dur = duration(take)
            hyp = asr(take)
            err = wer(line["text"], hyp)
            ratio = dur / ref
            ok = err <= MAX_WER and DUR_RANGE[0] <= ratio <= DUR_RANGE[1]
            # Rank takes: passing first, then by word errors, then by closeness to Willow's length.
            score = (0 if ok else 1, round(err, 3), abs(1 - ratio))
            print(f"  {line['id']} try {attempt} seed {seed}: {dur:.1f}s ({ratio:.2f}x willow) "
                  f"wer {err:.2f} {'ok' if ok else 'FAIL'} | {hyp}", flush=True)
            if best is None or score < best[0]:
                best = (score, take, dur, err, ratio, ok, hyp, seed)
            if ok:
                break
        score, take, dur, err, ratio, ok, hyp, seed = best
        shutil.copyfile(take, path)
        entry["lines"][line["id"]] = {"file": name, "duration": duration(path), "hash": h}
        qc[line["id"]] = {"mode": mode, "wer": round(err, 3), "ratio": round(ratio, 3), "ok": ok,
                          "seed": seed, "heard": hyp, "text": line["text"], "seconds": round(time.time() - t0, 1)}
        save()
        rendered += 1
        print(f"[sohee] {line['id']}  {dur:.1f}s  {'ok' if ok else 'STILL FAILING'}  "
              f"({rendered} done, {time.time() - started:.0f}s elapsed)", flush=True)
        if args.checkpoint_minutes and time.time() - last_checkpoint > args.checkpoint_minutes * 60:
            checkpoint()
            last_checkpoint = time.time()

    valid = {line["id"] for _, line in lines}
    for line_id in list(entry["lines"]):
        if line_id not in valid:
            del entry["lines"][line_id]
    save()

    # Summary: mode totals against Willow, and lines that still fail the check.
    for mode in book["modes"]:
        ids = [l["id"] for m, l in lines if m == mode and l["id"] in entry["lines"]]
        mine = sum(entry["lines"][i]["duration"] for i in ids)
        theirs = sum(willow[i]["duration"] for i in ids)
        if theirs:
            print(f"{mode:15s} sohee {mine:7.1f}s  willow {theirs:7.1f}s  ({mine / theirs:.2f}x)")
    failing = [i for i, q in qc.items() if not q["ok"]]
    print("still failing:", ", ".join(failing) or "none")
    print(f"rendered {rendered} lines in {time.time() - started:.0f}s")


if __name__ == "__main__":
    sys.exit(main())
