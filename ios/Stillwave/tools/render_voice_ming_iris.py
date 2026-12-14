#!/usr/bin/env python3
"""Render Stillwave's guided scripts in the Ming-3.0-tts "Iris" voice (Premium), offline.

Ming-3.0-tts-0.5B (inclusionAI, MIT licence for code and weights) is a 0.5B-parameter neural TTS
model. It runs only on this build machine; the app ships the resulting audio files.

Iris is the voice of tools/voice_samples/round2/ming3tts_freeform.mp3, which the owner picked.
That sample came from Ming's FREEFORM task, where the voice is invented from a style
instruction ("Speak as a soft, warm, calm female meditation guide, slowly and gently, close to
the microphone, with relaxed pauses."). It is a synthetic voice, not a recording of a real
person. FREEFORM can produce a different voice on each call, so it is NOT used per line here.
Instead every line uses Ming's zero-shot "TTS" task with that sample as the speaker reference
(prompt wav plus its exact text), so every line keeps the sample's voice:

    task "TTS", language_id "English", prompt_wav_path = the sample (decoded to wav),
    prompt_text = "Let yourself rest here... there's nothing you need to do. And with each breath
    out... you can let your body grow a little heavier... a little softer.",
    use_spk_emb=True, cfg 2.0, sigma 0.25, temperature 0, text normalisation off,
    default fragment splitting, float32 on CPU. The prompt is encoded once and cached, so
    every line conditions on the same latent.

This follows tools/render_voice.py (the Kokoro renderer) exactly where it can: the same
Scripts.json lines, the same "..." handling (each chunk rendered separately, with an explicit
0.55 s silence between chunks), the same trim(), 30 ms fades, ffmpeg encode chain, file naming
("iris_<id>.m4a") and FNV-1a hash. Differences:

* Ming reads fast, so each spoken chunk is slowed with ffmpeg atempo (MODE_TEMPO, never
  below 0.85 to avoid warbling). The explicit pauses are not stretched.
* Every line is checked: Whisper base.en (openai/whisper-base.en via transformers) transcribes
  the encoded file and the normalised words are compared with the script. A line fails when
  its word error rate is above 0.15 or its duration is under 0.5x or over 1.8x Willow's for the
  same line, or (for lines of 3 s or more) its speaker-embedding similarity to the sample is
  under 0.65; failed lines are re-rendered with a different seed (up to 4 retries) and the best
  take is kept. Per-line QC results go to <work>/qc.json.
* The manifest entry is written to tools/voice_manifests/iris.json, not VoiceManifest.json,
  which is merged separately.

Setup (Linux, CPU only; Python 3.12):
    python3.12 -m venv venv && . venv/bin/activate
    pip install torch==2.6.0 torchaudio==2.6.0      # CPU is fine; no GPU needed
    git clone https://github.com/inclusionAI/Ming-3.0-tts
    pip install -r Ming-3.0-tts/requirements.txt
    HF_HUB_DISABLE_XET=1 hf download inclusionAI/Ming-3.0-tts-0.5b --local-dir Ming-3.0-tts-0.5b
    # The repository's code assumes bfloat16 on CUDA. One-line fix in
    # Ming-3.0-tts/modeling_bailingmm.py so it runs in float32 on CPU:
    #     self.llm_dytpe = torch.bfloat16   ->   self.llm_dytpe = torch.float32
    # and, for the reference-audio prompt, in encode_prompt_latent():
    #     prompt_waveform.to(..., dtype=torch.bfloat16)   ->   dtype=torch.float32
    # (this script applies both edits itself if they are missing)
    apt-get install -y ffmpeg

Run from ios/Stillwave:
    python tools/render_voice_ming_iris.py --ming-repo /path/Ming-3.0-tts --model /path/Ming-3.0-tts-0.5b
    python tools/render_voice_ming_iris.py ... --only sleep.arrive.00     # spot-check one line

It is resumable: lines whose text hash already matches iris.json (and whose file exists)
are skipped.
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

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "Stillwave", "Resources")
SCRIPTS = os.path.join(RESOURCES, "Scripts.json")
VOICE_DIR = os.path.join(RESOURCES, "Voices")
MANIFEST = os.path.join(RESOURCES, "VoiceManifest.json")   # read only (Willow durations)
OUT_MANIFEST = os.path.join(ROOT, "tools", "voice_manifests", "iris.json")
PROMPT_MP3 = os.path.join(ROOT, "tools", "voice_samples", "round2", "ming3tts_freeform.mp3")
PROMPT_TEXT = ("Let yourself rest here... there's nothing you need to do. And with each breath out... "
               "you can let your body grow a little heavier... a little softer.")
SAMPLE_RATE = 24000

VOICE = {"key": "iris", "name": "Iris", "detail": "airy, calm", "premium": True}

# atempo per mode, chosen so each mode's total lands near Willow's (sleep slowest).
# Measured at tempo 1.0 with the Iris prompt, sleep lines ran about 0.85x Willow's length and
# meditate/focus about 1.07x, so sleep gets the most slow-down and focus almost none.
MODE_TEMPO = {"sleep": 0.86, "deepRelaxation": 0.90, "meditate": 0.95, "stressRelief": 0.93, "focus": 0.97}
MIN_TEMPO = 0.85
ELLIPSIS_PAUSE = 0.55     # seconds of silence for "..."

CFG, SIGMA = 2.0, 0.25
BASE_SEED = 1895          # infer.py's default seed
MAX_RETRIES = 4
MAX_WER = 0.15
DUR_RANGE = (0.5, 1.8)    # allowed duration relative to Willow's line
# Voice consistency: cosine similarity of the line's CAM++ speaker embedding (Ming's own
# campplus.onnx) with the sample's. Takes measured 0.75-0.88 while every other round-2 voice
# scored 0.67 or less, so a take under MIN_SPK on a line long enough to measure (MIN_SPK_SECONDS)
# counts as a failed take and is re-rendered. Very short lines give noisy embeddings.
MIN_SPK = 0.65
MIN_SPK_SECONDS = 3.0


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
    """Slow a mono float32 clip with ffmpeg atempo (pitch preserved)."""
    import numpy as np
    if abs(tempo - 1.0) < 1e-3:
        return audio
    tempo = max(MIN_TEMPO, tempo)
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


def render_line(tts, text, tempo, seed, prompt_wav):
    import numpy as np
    import torch
    import torchaudio.functional as AF
    seed_everything(seed)
    pieces = []
    for chunk, pause in chunks(text):
        wav = tts.synthesize(task="TTS", language_id="English", text=chunk,
                             prompt_wav_path=prompt_wav, prompt_text=PROMPT_TEXT, use_spk_emb=True,
                             cfg=CFG, sigma=SIGMA)
        wav = AF.resample(wav.float().cpu(), tts.sample_rate, SAMPLE_RATE)
        piece = trim(wav.reshape(-1).numpy().astype(np.float32))
        pieces.append(stretch(piece, tempo))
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


def words(text):
    # Whisper writes numbers as digits ("Eight..." -> "8."); spell them out before comparing.
    text = re.sub(r"\d+", lambda m: " " + _num_words(m.group()) + " ", text)
    text = text.lower().replace("’", "'").replace("-", " ")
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


DTYPE_FIXES = [
    ("self.llm_dytpe = torch.bfloat16", "self.llm_dytpe = torch.float32"),
    # encode_prompt_latent() casts the reference audio to bfloat16; the CPU model is float32.
    ("waveform = prompt_waveform.to(device=self.device, dtype=torch.bfloat16)",
     "waveform = prompt_waveform.to(device=self.device, dtype=torch.float32)"),
]


def ensure_dtype_fix(repo):
    path = os.path.join(repo, "modeling_bailingmm.py")
    with open(path) as f:
        src = f.read()
    fixed = src
    for old, new in DTYPE_FIXES:
        fixed = fixed.replace(old, new)
    if fixed != src:
        with open(path, "w") as f:
            f.write(fixed)
        print("applied float32 dtype fixes to modeling_bailingmm.py", flush=True)


def load_model(repo, model_path, threads):
    import torch
    from loguru import logger
    logger.remove()
    logger.add(sys.stderr, level="WARNING")
    ensure_dtype_fix(repo)
    sys.path.insert(0, repo)
    os.chdir(repo)  # the repo loads data/ files relative to its root
    torch.set_num_threads(threads)
    import ming_tts
    from transformers import AutoTokenizer

    # MingTTS.__init__ hard-codes bfloat16 on CUDA; build the same object in float32 on CPU.
    tts = ming_tts.MingTTS.__new__(ming_tts.MingTTS)
    tts.device = "cpu"
    tts.local_path = model_path
    tts.model = ming_tts.BailingMMNativeForConditionalGeneration.from_pretrained(
        model_path, torch_dtype=torch.float32, low_cpu_mem_usage=True).eval().to(torch.float32).to("cpu")
    tts.model.tokenizer = AutoTokenizer.from_pretrained(model_path, trust_remote_code=True)
    tts.sample_rate = tts.model.config.audio_tokenizer_config.sample_rate
    tts.patch_size = tts.model.patch_size
    tts.spkemb_extractor = ming_tts.SpkembExtractor(os.path.join(model_path, "campplus.onnx"))
    tts.text_normalization = False
    tts._normalizer = None
    tts.cache_prompts = True
    tts._prompt_cache = {}
    return tts


def load_speaker_check(model_path, reference):
    """Return f(path) -> cosine similarity of the clip's speaker embedding with the reference's."""
    import numpy as np
    import torch
    from spkemb_extractor import SpkembExtractor
    ex = SpkembExtractor(os.path.join(model_path, "campplus.onnx"))

    def emb(path):
        pcm = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "1",
                              "-ar", "16000", "pipe:1"], capture_output=True, check=True).stdout
        e = np.asarray(ex(torch.from_numpy(np.frombuffer(pcm, dtype=np.float32).copy()).unsqueeze(0)))
        e = e.reshape(-1)
        return e / np.linalg.norm(e)
    ref = emb(reference)
    return lambda path: float(ref @ emb(path))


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
    parser = argparse.ArgumentParser()
    parser.add_argument("--ming-repo", required=True, help="clone of github.com/inclusionAI/Ming-3.0-tts")
    parser.add_argument("--model", required=True, help="local Ming-3.0-tts-0.5b snapshot")
    parser.add_argument("--only", action="append", help="line id(s) to render")
    parser.add_argument("--force", action="store_true", help="re-render even if hashes match")
    parser.add_argument("--threads", type=int, default=4)
    parser.add_argument("--tempo", type=float, help="override MODE_TEMPO for every mode (pacing tests)")
    parser.add_argument("--work", default=os.path.join(tempfile.gettempdir(), "ming_iris_takes"),
                        help="scratch folder for candidate takes")
    args = parser.parse_args()
    args.ming_repo, args.model = os.path.abspath(args.ming_repo), os.path.abspath(args.model)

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
    qc = entry.pop("qc", {})
    os.makedirs(VOICE_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(OUT_MANIFEST), exist_ok=True)
    os.makedirs(args.work, exist_ok=True)

    def save():
        out = dict(entry)
        with open(OUT_MANIFEST, "w") as f:
            json.dump(out, f, indent=1, sort_keys=True)
            f.write("\n")
        with open(os.path.join(args.work, "qc.json"), "w") as f:
            json.dump(qc, f, indent=1, sort_keys=True)

    # The prompt: the picked sample decoded to mono wav (Ming loads wav through soundfile).
    prompt_wav = os.path.join(args.work, "iris_prompt.wav")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", PROMPT_MP3, "-ac", "1", prompt_wav], check=True)

    started = time.time()
    tts = load_model(args.ming_repo, args.model, args.threads)
    asr = load_asr()
    similarity = load_speaker_check(args.model, PROMPT_MP3)
    print(f"model loaded in {time.time() - started:.0f}s", flush=True)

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
            audio = render_line(tts, line["text"], args.tempo or MODE_TEMPO.get(mode, 0.85), seed, prompt_wav)
            take = os.path.join(args.work, f"{name}_{attempt}.m4a")
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
                sf.write(tmp.name, audio, SAMPLE_RATE)
                encode(tmp.name, take)
                os.unlink(tmp.name)
            dur = duration(take)
            hyp = asr(take)
            err = wer(line["text"], hyp)
            ratio = dur / ref
            spk = similarity(take)
            ok = (err <= MAX_WER and DUR_RANGE[0] <= ratio <= DUR_RANGE[1]
                  and (spk >= MIN_SPK or dur < MIN_SPK_SECONDS))
            # Rank takes: passing first, then by word errors, then by voice match, then by
            # closeness to Willow's length.
            score = (0 if ok else 1, round(err, 3), -round(spk, 2), abs(1 - ratio))
            print(f"  {line['id']} try {attempt} seed {seed}: {dur:.1f}s ({ratio:.2f}x willow) "
                  f"wer {err:.2f} spk {spk:.2f} {'ok' if ok else 'FAIL'} | {hyp}", flush=True)
            if best is None or score < best[0]:
                best = (score, take, dur, err, ratio, ok, hyp, seed, spk)
            if ok:
                break
        score, take, dur, err, ratio, ok, hyp, seed, spk = best
        shutil.copyfile(take, path)
        entry["lines"][line["id"]] = {"file": name, "duration": duration(path), "hash": h}
        qc[line["id"]] = {"mode": mode, "wer": round(err, 3), "ratio": round(ratio, 3), "ok": ok,
                          "spk": round(spk, 3), "seed": seed, "heard": hyp, "text": line["text"], "seconds": round(time.time() - t0, 1)}
        save()
        rendered += 1
        print(f"[iris] {line['id']}  {dur:.1f}s  {'ok' if ok else 'STILL FAILING'}  "
              f"({rendered} done, {time.time() - started:.0f}s elapsed)", flush=True)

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
            print(f"{mode:15s} iris {mine:7.1f}s  willow {theirs:7.1f}s  ({mine / theirs:.2f}x)")
    failing = [i for i, q in qc.items() if not q["ok"]]
    print("still failing:", ", ".join(failing) or "none")
    print(f"rendered {rendered} lines in {time.time() - started:.0f}s")


if __name__ == "__main__":
    sys.exit(main())
