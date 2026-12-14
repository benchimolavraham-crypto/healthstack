#!/usr/bin/env python3
"""Prototype of two new music layers for Stillwave, rendered as MP3 previews.

* Rhythm: a felt, repetitive pulse under the music.
    heartbeat  soft "lub-dub" thumps that slow from 62 to 52 bpm over the session
    tribal     a slow two-drum groove (66 bpm) of low tom and frame drum
    shamanic   a steady frame drum at about 4 beats a second
* Chant: wordless vocal layers that breathe with the guide's breathing pattern.
    throat     a deep male drone with a whistled overtone melody, inspired by Tuvan and
               Mongolian throat singing (khoomei / sygyt over a kargyraa-style undertone)
    choir      wordless female voices ("ah" opening to "oo") singing slow phrases in a
               minor pentatonic mode

Every chant phrase starts as an exhale starts and ends before the next inhale, so the
voices, the music's swell and the light all follow one breath. Chants are wordless on
purpose: background speech and lyrics compete with the spoken guidance, while wordless
sound does not.

All sound is synthesised (additive formant synthesis), so nothing is sampled or recorded.
This file is a design prototype; MusicCore.swift will get the same layers once approved.

    python3 tools/music_layers.py      # writes tools/music_samples/layer_*.mp3
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from music_preview import (SR, hz, hall_reverb, render_music, tone_and_noise, load_voice,  # noqa: E402
                           write_mp3, add, ROOT)
import json  # noqa: E402

# Vowel formants (frequency Hz, bandwidth Hz) from standard phonetics tables.
VOWELS = {
    "female_ah": [(800, 80), (1150, 90), (2900, 120), (3900, 130)],
    "female_oo": [(350, 60), (600, 70), (2700, 110), (3800, 130)],
    "male_oh": [(450, 70), (800, 80), (2830, 110), (3500, 130)],
    "male_ah": [(700, 80), (1220, 90), (2600, 110), (3300, 130)],
}


def formant_gain(freqs, formants):
    """Cascade of two-pole resonances, each normalised to unity at DC."""
    g = np.ones_like(freqs)
    for f0, bw in formants:
        g *= f0 ** 2 / np.sqrt((f0 ** 2 - freqs ** 2) ** 2 + (bw * freqs) ** 2)
    return g


def breath_phases(seconds, inhale, exhale, start=2.0):
    """(exhale_start, exhale_length) for every breath in the clip."""
    out, t = [], start
    while t < seconds:
        out.append((t + inhale, exhale))
        t += inhale + exhale
    return out


def sung_note(f0_start, f0_end, length, vowel_a, vowel_b, rng, vibrato=0.006, breath=0.05,
              subharmonic=0.0, max_freq=5000.0):
    """One sustained sung note via additive synthesis with moving formants.

    The pitch glides from f0_start to f0_end in the first 15% (portamento), vibrato grows
    in after the onset, and the vowel morphs from vowel_a to vowel_b across the note.
    """
    n = int(length * SR)
    t = np.arange(n) / SR
    glide = np.minimum(1, t / (0.15 * length))
    f0 = f0_start * (f0_end / f0_start) ** (glide * glide * (3 - 2 * glide))
    vib_depth = vibrato * np.minimum(1, np.maximum(0, (t - 0.6) / 1.2))
    vib_rate = 5.0 + rng.random() * 0.6
    f0 = f0 * (1 + vib_depth * np.sin(2 * np.pi * vib_rate * t + rng.random() * 6.28))
    # Slow random wander so it doesn't sound like a machine.
    f0 *= 1 + 0.002 * np.sin(2 * np.pi * (0.13 + 0.1 * rng.random()) * t + rng.random() * 6.28)
    phase = np.cumsum(f0) / SR
    morph = t / length
    block = 512
    blocks = np.arange(0, n, block)
    out = np.zeros(n)
    base = float(np.mean(f0))
    kmax = int(max_freq / base)
    harmonics = [(k, 1.0) for k in range(1, kmax + 1)]
    if subharmonic > 0:
        harmonics += [(k - 0.5, subharmonic) for k in range(1, kmax + 1)]
    for k, weight in harmonics:
        # Per-block formant gain, interpolated to samples.
        fk = f0[blocks] * k
        m = morph[blocks]
        ga = formant_gain(fk, VOWELS[vowel_a])
        gb = formant_gain(fk, VOWELS[vowel_b])
        gain = (ga * (1 - m) + gb * m) * k ** -1.15 * weight
        gain = np.interp(np.arange(n), blocks, gain)
        out += np.sin(2 * np.pi * k * phase) * gain
    # Breath: noise shaped by the second and third formants.
    noise = rng.standard_normal(n)
    spec = np.fft.rfft(noise)
    freqs = np.fft.rfftfreq(n, 1 / SR)
    shape = formant_gain(freqs, VOWELS[vowel_a][1:3]) / 40
    noise = np.fft.irfft(spec * shape, n)
    out = out / (np.max(np.abs(out)) + 1e-9) + breath * noise / (np.std(noise) + 1e-9) * 0.1
    # Phrase envelope: soft attack, long release.
    env = np.minimum(1, t / 0.9) * np.minimum(1, (length - t) / 1.6)
    return out * np.clip(env, 0, 1)


def choir_layer(root, seconds, inhale, exhale, seed=21):
    rng = np.random.default_rng(seed)
    out = np.zeros((2, int(seconds * SR)))
    scale = [0, 3, 5, 7, 10, 12]      # minor pentatonic
    step = 2
    for i, (start, length) in enumerate(breath_phases(seconds, inhale, exhale)):
        if i % 4 == 3:                # rest every fourth breath: silence deepens relaxation
            continue
        notes = 2 if length < 7 else 3
        note_len = length * 0.95 / notes
        prev = root + 12 + scale[step]
        for j in range(notes):
            r = rng.random()
            step = max(0, min(len(scale) - 1, step + (-1 if r < 0.45 else (1 if r < 0.8 else 0))))
            if j == notes - 1:
                step = rng.choice([0, 2, 3])          # phrases settle on stable tones
            midi = root + 12 + scale[step]
            t0 = start + j * note_len
            for v, (offset, pan, gain) in enumerate([(0, -0.35, 0.55), (0.04, 0.35, 0.45), (-12.0, 0.0, 0.0)]):
                if gain == 0:
                    continue
                f = hz(midi + offset)
                note = sung_note(hz(prev + offset), f, note_len * 1.15, "female_ah", "female_oo", rng,
                                 breath=0.07)
                gl, gr = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
                add(out, int(t0 * SR), note * gain * gl * 0.11, note * gain * gr * 0.11)
            # A low sustained fifth under the phrase, like a second singer.
            if j == 0:
                hold = sung_note(hz(root + 7), hz(root + 7), length * 0.95, "female_oo", "female_oo", rng,
                                 vibrato=0.003, breath=0.04)
                add(out, int(t0 * SR), hold * 0.05, hold * 0.05)
            prev = midi
    return out


def throat_layer(root, seconds, inhale, exhale, seed=31):
    """Deep drone on each exhale with a whistled overtone melody above it."""
    rng = np.random.default_rng(seed)
    out = np.zeros((2, int(seconds * SR)))
    f0 = hz(root - 12)                 # e.g. D2 ~ 73 Hz
    # Whistle harmonics, roughly 0.8-1.4 kHz over a ~70 Hz drone, where sygyt melodies sit.
    overtones = [12, 14, 15, 16, 18, 16, 15, 14]
    pos = 0
    for i, (start, length) in enumerate(breath_phases(seconds, inhale, exhale)):
        if i % 4 == 3:
            continue
        drone = sung_note(f0, f0, length * 0.98, "male_oh", "male_ah", rng, vibrato=0.0015, breath=0.03,
                          subharmonic=0.35, max_freq=3500)
        n = len(drone)
        t = np.arange(n) / SR
        # Whistle: one harmonic made loud and pure, stepping through the melody.
        steps = 3 if length >= 7 else 2
        seg = n // steps
        target = np.zeros(n)
        for s in range(steps):
            pos = (pos + (1 if rng.random() < 0.7 else -1)) % len(overtones)
            target[s * seg:(s + 1) * seg] = overtones[pos]
        target[steps * seg:] = target[steps * seg - 1]
        # Glide between harmonics over ~0.12 s.
        k = int(0.12 * SR)
        smooth = np.convolve(target, np.ones(k) / k, mode="same")
        smooth[:k] = target[k]
        phase = np.cumsum(f0 * smooth) / SR
        whistle = np.sin(2 * np.pi * phase)
        wenv = np.minimum(1, np.maximum(0, (t - 1.0) / 1.2)) * np.minimum(1, (n / SR - t) / 1.4)
        sig = drone * 0.16 + whistle * np.clip(wenv, 0, 1) * 0.07
        add(out, int(start * SR), sig, sig)
    return out


def thump(length, f_hi, f_lo, decay, amp, rng, noise=0.0, noise_decay=0.01, cutoff=0.25):
    n = int(length * SR)
    t = np.arange(n) / SR
    freq = f_lo + (f_hi - f_lo) * np.exp(-t / 0.03)
    body = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.exp(-t / decay)
    if noise > 0:
        white = rng.random(n) * 2 - 1
        lp = np.zeros(n)
        acc = 0.0
        for i in range(min(n, int(noise_decay * 8 * SR))):
            acc += (white[i] - acc) * cutoff
            lp[i] = acc
        body = body + lp * noise * np.exp(-t / noise_decay)
    return body * amp * np.minimum(1, t / 0.002)


def rhythm_layer(kind, seconds, session_seconds=None, seed=41):
    rng = np.random.default_rng(seed)
    out = np.zeros((2, int(seconds * SR)))
    total = session_seconds or seconds
    if kind == "heartbeat":
        t = 1.0
        while t < seconds:
            bpm = 62 - 10 * min(1, t / total)
            lub = thump(0.5, 75, 42, 0.11, 0.42, rng)
            dub = thump(0.4, 85, 50, 0.08, 0.26, rng)
            add(out, int(t * SR), lub, lub)
            add(out, int((t + 0.30) * SR), dub, dub)
            t += 60 / bpm * (1 + (rng.random() - 0.5) * 0.02)
    elif kind == "tribal":
        beat = 60 / 66 / 2            # eighth notes at 66 bpm
        pattern = [("dum", 1.0), None, None, ("tak", 0.7), ("dum", 0.8), None, ("tak", 0.6), ("tak", 0.35)]
        t, i = 1.0, 0
        while t < seconds:
            hit = pattern[i % len(pattern)]
            swing = beat * 0.08 if i % 2 else 0
            if hit:
                name, vel = hit
                vel *= 0.9 + 0.2 * rng.random()
                if name == "dum":
                    s = thump(0.9, 110, 58, 0.24, 0.40 * vel, rng, noise=0.10, noise_decay=0.01)
                    pan = -0.1
                else:
                    s = thump(0.5, 240, 170, 0.09, 0.16 * vel, rng, noise=0.22, noise_decay=0.02, cutoff=0.45)
                    pan = 0.25
                gl, gr = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
                add(out, int((t + swing) * SR), s * gl, s * gr)
            t += beat
            i += 1
    elif kind == "shamanic":
        t, b = 1.0, 0
        while t < seconds:
            accent = b % 4 == 0
            s = thump(0.8, 118, 52, 0.20, (0.20 if accent else 0.14) * (0.92 + 0.16 * rng.random()), rng,
                      noise=0.06, noise_decay=0.012)
            add(out, int(t * SR), s, s)
            t += 1 / 3.9 + (rng.random() - 0.5) * 0.008
            b += 1
    return out * 1.6


def mix(*layers):
    n = min(layer.shape[1] for layer in layers)
    return sum(layer[:, :n] for layer in layers)


def with_voice(mode, voice_key, line_ids, seconds, bed, start=4.0):
    """Lay the guide voice over a bed, ducking the bed under speech as the app does."""
    manifest = json.load(open(os.path.join(ROOT, "Stillwave", "Resources", "VoiceManifest.json")))
    scripts = json.load(open(os.path.join(ROOT, "Stillwave", "Resources", "Scripts.json")))
    pauses = {line["id"]: line["pause"] for seg in scripts["modes"][mode]["segments"] for line in seg["lines"]}
    voice = next(v for v in manifest["voices"] if v["key"] == voice_key)
    n = bed.shape[1]
    track = np.zeros(n)
    speaking = np.zeros(n)
    t = start
    for line_id in line_ids:
        entry = voice["lines"][line_id]
        audio = load_voice(os.path.join(ROOT, "Stillwave", "Resources", "Voices", entry["file"] + ".m4a"))
        i0 = int(t * SR)
        k = min(len(audio), n - i0)
        if k <= 0:
            break
        track[i0:i0 + k] += audio[:k] * 0.9
        speaking[i0:i0 + k] = 1
        t += entry["duration"] + pauses[line_id] * 1.3 + 0.6
    kernel = np.ones(int(0.3 * SR)) / int(0.3 * SR)
    duck = np.convolve(speaking, kernel, mode="same")
    return bed * (1 - 0.35 * duck) + np.stack([track, track])


def main():
    sec = 60
    master = 0.5 * 0.8
    ramp = np.minimum(1, np.arange(int(sec * SR)) / SR / 4)

    def music(style, root, calm, seconds=sec):
        return hall_reverb(render_music(style, root, calm, seconds)) * 0.65

    def wet(x, amount=0.5):
        return hall_reverb(x, wet=amount)

    # 1. Rhythm on its own under the gentlest music.
    write_mp3(mix(music("ambient", 53, False), wet(rhythm_layer("heartbeat", sec, 600), 0.25)) * master * ramp,
              "layer_1_heartbeat")
    write_mp3(mix(music("melodic", 52, False), wet(rhythm_layer("tribal", sec), 0.3)) * master * ramp,
              "layer_2_tribal_groove")
    write_mp3(mix(music("bowls", 49, False), wet(rhythm_layer("shamanic", sec), 0.3)) * master * ramp,
              "layer_3_shamanic_drum")
    # 2. Chants, breathing with a 4 s in / 6 s out pattern.
    write_mp3(mix(music("ambient", 49, False), wet(throat_layer(49, sec, 4, 6), 0.45),
                  wet(rhythm_layer("shamanic", sec), 0.3) * 0.8) * master * ramp,
              "layer_4_throat_singing_with_drum")
    write_mp3(mix(music("ambient", 50, False), wet(choir_layer(50, sec, 4, 6), 0.6),
                  wet(rhythm_layer("tribal", sec), 0.3) * 0.8) * master * ramp,
              "layer_5_warrior_choir_with_groove")
    # 3. A full Sleep mix: heartbeat + soft choir + noise + Willow, 4 s in / 8 s out.
    sec2 = 90
    ramp2 = np.minimum(1, np.arange(int(sec2 * SR)) / SR / 6)
    bed = mix(hall_reverb(render_music("ambient", 50, True, sec2)) * 0.55,
              wet(rhythm_layer("heartbeat", sec2, 400), 0.25) * 0.8,
              wet(choir_layer(50, sec2, 4, 8, seed=5), 0.65) * 0.7,
              tone_and_noise(sec2, 170, 2.5, 0.35, "brown", 0.6)) * 0.8 * ramp2
    lines = [f"sleep.arrive.0{i}" for i in range(8)]
    write_mp3(with_voice("sleep", "willow", lines, sec2, bed), "layer_6_sleep_full_mix")


if __name__ == "__main__":
    sys.exit(main())
