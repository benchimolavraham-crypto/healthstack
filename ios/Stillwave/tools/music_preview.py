#!/usr/bin/env python3
"""Offline preview of Stillwave's generative music (a numpy port of MusicCore.swift).

Renders short MP3s of each music style, plus full-session previews that mix music, noise,
binaural tone and the recorded guide voice the way the app does, so the sound can be
judged without building the app.

    python3 tools/music_preview.py                 # writes tools/music_samples/*.mp3

The reverb is an approximation of AVAudioUnitReverb's Large Hall 2 (a decaying-noise
impulse response), so the room sound differs slightly from the app.
"""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy.signal import fftconvolve

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "tools", "music_samples")

CHORDS = [[0, 7, 14, 16], [-3, 4, 7, 12], [5, 9, 12, 16], [2, 9, 12, 17], [7, 12, 14, 19], [4, 11, 14, 19]]
TRANSITIONS = [[2, 1, 3, 5], [2, 3, 0], [0, 1, 4, 3], [4, 2, 0], [0, 1], [1, 2]]
PENTATONIC = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
STYLES = {"ambient": 1, "bowls": 2, "melodic": 3, "trance": 4}


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def warm(phase):
    x = 2 * np.pi * phase
    return (np.sin(x) + 0.18 * np.sin(2 * x) + 0.06 * np.sin(3 * x)) / 1.2


def soft(phase):
    x = 2 * np.pi * phase
    return (np.sin(x) + 0.42 * np.sin(2 * x) + 0.2 * np.sin(3 * x) + 0.09 * np.sin(4 * x) + 0.04 * np.sin(5 * x)) / 1.5


def pan_gains(p):
    p = max(-0.8, min(0.8, p))
    return np.sqrt((1 - p) / 2) * 1.41, np.sqrt((1 + p) / 2) * 1.41


def add(buf, start, sig_l, sig_r):
    n = min(len(sig_l), buf.shape[1] - start)
    if n > 0:
        buf[0, start:start + n] += sig_l[:n]
        buf[1, start:start + n] += sig_r[:n]


def render_music(style, root, calm, seconds, seed=7):
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    out = np.zeros((2, n))
    t_all = np.arange(n) / SR
    s = STYLES[style]

    # Pads: chords crossfade (attack tau 2.2 s, release tau 3 s).
    if s in (1, 3, 4):
        chord, t = 0, 0.2
        events = []
        while t < seconds:
            options = TRANSITIONS[chord]
            chord = options[int(rng.random() * len(options)) % len(options)]
            events.append((t, chord))
            t += (22 if calm else 15) + rng.random() * 6
        bright = not calm and s != 2
        gain = 0.055 if calm else 0.06
        for i, (start, c) in enumerate(events):
            release = events[i + 1][0] if i + 1 < len(events) else seconds + 30
            notes = [(root + CHORDS[c][k], gain, k / 3 - 0.5) for k in range(4)]
            notes.append((root + CHORDS[c][0] - 12, gain * 0.9, 0.0))
            end = min(seconds, release + 25)
            idx0 = int(start * SR)
            tt = np.arange(int((end - start) * SR)) / SR
            env = np.where(tt < release - start,
                           1 - np.exp(-tt / 2.2),
                           (1 - np.exp(-(release - start) / 2.2)) * np.exp(-(tt - (release - start)) / 3.0))
            for midi, g, p in notes:
                f = hz(midi)
                table = soft if bright else warm
                ph = rng.random(3)
                sig = (table(ph[0] + f * 0.9965 * tt) + table(ph[1] + f * tt) + table(ph[2] + f * 1.0035 * tt)) * 0.33
                sig *= env * g
                gl, gr = pan_gains(p)
                add(out, idx0, sig * gl, sig * gr)

    # Plucks: FM with decaying index.
    if s in (1, 3):
        t, step = 6.0, 2
        while t < seconds:
            r = rng.random()
            move = -1 if r < 0.35 else (1 if r < 0.7 else (2 if r < 0.85 else -2))
            step = max(1, min(len(PENTATONIC) - 2, step + move))
            f = hz(root + 12 + PENTATONIC[step])
            amp = (0.05 if calm else 0.07) * (0.8 + 0.4 * rng.random())
            p = (rng.random() - 0.5) * 0.9
            tt = np.arange(int(min(8, seconds - t) * SR)) / SR
            index = 1.6 * np.exp(-tt / 0.35)
            sig = np.sin(2 * np.pi * f * tt + index * np.sin(2 * np.pi * f * tt))
            sig *= amp * np.exp(-tt / 2.4) * np.minimum(1, tt / 0.004)
            gl, gr = pan_gains(p)
            add(out, int(t * SR), sig * gl, sig * gr)
            if s == 3:
                lo, hi = (4, 9) if calm else (2.2, 6)
            else:
                lo, hi = (14, 30) if calm else (8, 20)
            t += lo + rng.random() * (hi - lo)

    # Singing bowls.
    if s == 2:
        t = 1.0
        while t < seconds:
            pick = [0, 7, 12, -5][int(rng.random() * 4) % 4]
            f = hz(root + pick)
            strength = 0.09 * (0.75 + 0.5 * rng.random())
            lfo = rng.random()
            tt = np.arange(int(min(40, seconds - t) * SR)) / SR
            wobble = 1 - 0.22 * (0.5 + 0.5 * np.sin(2 * np.pi * (lfo + 0.9 * tt)))
            sig = (np.sin(2 * np.pi * f * tt) * strength * np.exp(-tt / 11)
                   + np.sin(2 * np.pi * f * 2.71 * tt) * strength * 0.55 * np.exp(-tt / 7) * wobble
                   + np.sin(2 * np.pi * f * 5.15 * tt) * strength * 0.3 * np.exp(-tt / 4)
                   + np.sin(2 * np.pi * f * 8.3 * tt) * strength * 0.12 * np.exp(-tt / 2.2))
            sig *= np.minimum(1, tt / 0.01) * 0.85
            add(out, int(t * SR), sig, sig)
            t += 12 + rng.random() * 16

    # Drone.
    if s in (2, 4) or (s == 1 and calm):
        target = 0.025 if s == 1 else 0.045
        amp = target * (1 - np.exp(-t_all / 3.0))
        swell = 0.8 + 0.2 * np.sin(2 * np.pi * 0.04 * t_all)
        sig = (warm(hz(root - 12) * t_all) + 0.6 * warm(hz(root - 5) * t_all)) * amp * swell
        out += sig

    # Frame drum at ~3.9 beats per second.
    if s == 4:
        t, beat = 1.5, 0
        decay_len = int(0.9 * SR)
        tt = np.arange(decay_len) / SR
        while t < seconds:
            accent = beat % 4 == 0
            beat += 1
            amp = 0.6 * (0.30 if accent else 0.22) * (0.92 + 0.16 * rng.random())
            noise_amp = 0.6 * (0.10 if accent else 0.07)
            freq = 52 + (118 - 52) * np.exp(-tt / 0.035)
            phase = np.cumsum(freq) / SR
            body = np.sin(2 * np.pi * phase) * amp * np.exp(-tt / 0.20)
            white = rng.random(decay_len) * 2 - 1
            lp = np.zeros(decay_len)
            acc = 0.0
            for i in range(int(0.08 * SR)):  # noise decays in ~12 ms; 80 ms is plenty
                acc += (white[i] - acc) * 0.25
                lp[i] = acc
            sig = body + lp * noise_amp * np.exp(-tt / 0.012)
            add(out, int(t * SR), sig, sig)
            t += 1 / 3.9 + (rng.random() - 0.5) * 0.008

    bus = 2.2 * (0.92 + 0.08 * np.sin(2 * np.pi * 0.05 * t_all))
    return np.clip(out * bus, -1, 1)


def hall_reverb(x, wet=0.45, rt60=2.8, seed=3):
    rng = np.random.default_rng(seed)
    length = int(rt60 * 1.2 * SR)
    t = np.arange(length) / SR
    decay = np.exp(-6.91 * t / rt60)
    ir = np.zeros((2, length))
    for ch in range(2):
        noise = rng.standard_normal(length) * decay
        # Darker tail: one-pole low-pass.
        y = np.zeros(length)
        acc = 0.0
        a = 0.35
        for i in range(length):
            acc += (noise[i] - acc) * a
            y[i] = acc
        pre = int(0.02 * SR)
        ir[ch, pre:] = y[:length - pre]
        ir[ch] /= np.sqrt(np.sum(ir[ch] ** 2))
    wet_sig = np.stack([fftconvolve(x[ch], ir[ch])[:x.shape[1]] for ch in range(2)])
    return (1 - wet) * x + wet * wet_sig


def tone_and_noise(seconds, carrier, beat, tone_level, noise, noise_level, seed=11):
    """Approximation of SynthCore: binaural sine pair + coloured noise (pre-master)."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    left = np.sin(2 * np.pi * (carrier - beat / 2) * t)
    right = np.sin(2 * np.pi * (carrier + beat / 2) * t)
    tone = np.stack([left, right]) * 0.16 * tone_level
    white = rng.random(n) * 2 - 1
    if noise == "brown":
        y = np.zeros(n)
        acc = 0.0
        for i in range(n):
            acc = acc * 0.997 + white[i] * 0.02
            y[i] = acc
        col = y / (np.sqrt(np.mean(y ** 2)) + 1e-9) * 0.058
    elif noise == "pink":
        from scipy.signal import lfilter
        b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
        a = [1, -2.494956002, 2.017265875, -0.522189400]
        y = lfilter(b, a, white)
        col = y / (np.sqrt(np.mean(y ** 2)) + 1e-9) * 0.058
    else:
        col = np.zeros(n)
    return tone + np.stack([col, col]) * noise_level


def load_voice(path):
    with tempfile.NamedTemporaryFile(suffix=".raw", delete=False) as tmp:
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "1",
                        "-ar", str(SR), tmp.name], check=True)
        data = np.fromfile(tmp.name, dtype=np.float32)
        os.unlink(tmp.name)
    return data.astype(np.float64)


def write_mp3(stereo, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    peak = np.max(np.abs(stereo))
    if peak > 0.98:
        stereo = stereo * (0.98 / peak)
    fade = int(2.0 * SR)
    stereo[:, -fade:] *= np.linspace(1, 0, fade)
    with tempfile.NamedTemporaryFile(suffix=".raw", delete=False) as tmp:
        stereo.T.astype(np.float32).tofile(tmp.name)
        path = os.path.join(OUT_DIR, name + ".mp3")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2",
                        "-i", tmp.name, "-c:a", "libmp3lame", "-b:a", "160k", path], check=True)
        os.unlink(tmp.name)
    print("wrote", path)
    return path


def session_preview(mode, style, root, calm, seconds, voice_key, line_ids, noise, noise_level,
                    carrier, beat, music_level=0.65, master=0.8, tone_level=0.35):
    """Mix like SessionController: master fade-in, voice ducking of tone/noise (0.6) and music (0.7)."""
    manifest = json.load(open(os.path.join(ROOT, "Stillwave", "Resources", "VoiceManifest.json")))
    scripts = json.load(open(os.path.join(ROOT, "Stillwave", "Resources", "Scripts.json")))
    pauses = {l["id"]: l["pause"] for seg in scripts["modes"][mode]["segments"] for l in seg["lines"]}
    voice = next(v for v in manifest["voices"] if v["key"] == voice_key)
    n = int(seconds * SR)
    t_all = np.arange(n) / SR
    voice_track = np.zeros(n)
    speaking = np.zeros(n)
    t = 3.0
    for line_id in line_ids:
        entry = voice["lines"][line_id]
        audio = load_voice(os.path.join(ROOT, "Stillwave", "Resources", "Voices", entry["file"] + ".m4a"))
        i0 = int(t * SR)
        k = min(len(audio), n - i0)
        if k <= 0:
            break
        voice_track[i0:i0 + k] += audio[:k] * 0.9
        speaking[i0:i0 + k] = 1
        t += entry["duration"] + pauses[line_id] * 1.3 + 0.6
    # Smooth the ducking like the app's per-sample smoothing (~0.3 s).
    kernel = np.ones(int(0.3 * SR)) / int(0.3 * SR)
    duck = np.convolve(speaking, kernel, mode="same")
    ramp = np.minimum(1, t_all / 8.0)
    music = hall_reverb(render_music(style, root, calm, seconds)) * music_level * master * ramp * (1 - 0.3 * duck)
    bed = tone_and_noise(seconds, carrier, beat, tone_level, noise, noise_level) * master * ramp * (1 - 0.4 * duck)
    return music + bed + np.stack([voice_track, voice_track])


def main():
    seconds = 50
    for style, root, calm in [("ambient", 50, True), ("ambient", 53, False), ("bowls", 49, False),
                              ("melodic", 52, False), ("trance", 49, False)]:
        name = f"music_{style}{'_sleep' if calm else ''}"
        write_mp3(hall_reverb(render_music(style, root, calm, seconds)) * 0.5 * 0.8, name)

    sleep_lines = [f"sleep.arrive.0{i}" for i in range(8)]
    write_mp3(session_preview("sleep", "ambient", 50, True, 90, "willow", sleep_lines, "brown", 0.6,
                              170, 2.5, music_level=0.55), "session_sleep_willow")
    medi_lines = [f"meditate.arrive.0{i}" for i in range(6)]
    write_mp3(session_preview("meditate", "bowls", 49, False, 75, "willow", medi_lines, "off", 0.0,
                              210, 7, music_level=0.65, tone_level=0.0), "session_meditate_willow")


if __name__ == "__main__":
    sys.exit(main())
