#!/usr/bin/env python3
"""One 60-second preview per mode, using the app's default beat, chant, music, noise and
binaural settings (see SCIENCE.md §14). Writes tools/music_samples/mode_*.mp3.

    python3 tools/mode_previews.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from music_preview import SR, hall_reverb, render_music, tone_and_noise, write_mp3  # noqa: E402
from music_layers import rhythm_layer, choir_layer, throat_layer, mix  # noqa: E402

# mode: music style, root, calm, rhythm, rhythm level, chant, chant level, breath (in, out),
#       carrier, beat Hz (0 = off), noise, noise level.  Levels are relative to 0.5 in the app.
MODES = {
    "sleep":           ("ambient", 50, True,  "heartbeat", 0.35, "choir",  0.35, (4, 8), 170, 2.5, "brown", 0.6),
    "deep_relaxation": ("ambient", 53, False, "heartbeat", 0.5,  "throat", 0.5,  (4, 6), 190, 5,   "pink",  0.4),
    "meditate":        ("bowls",   49, False, "shamanic",  0.5,  "throat", 0.5,  (4, 6), 210, 0,   "off",   0.0),
    "stress_relief":   ("melodic", 52, False, "tribal",    0.5,  "choir",  0.5,  (4, 6), 210, 10,  "pink",  0.4),
    "focus":           ("ambient", 55, False, "tribal",    0.3,  None,     0.0,  (5, 5), 240, 16,  "brown", 0.45),
}


def main():
    sec = 60
    ramp = np.minimum(1, np.arange(int(sec * SR)) / SR / 4)
    for name, (style, root, calm, rhythm, r_level, chant, c_level, (inhale, exhale),
               carrier, beat, noise, n_level) in MODES.items():
        layers = [hall_reverb(render_music(style, root, calm, sec)) * (0.55 if calm else 0.65),
                  hall_reverb(rhythm_layer(rhythm, sec, 600), wet=0.25) * (r_level / 0.5)]
        if chant == "choir":
            layers.append(hall_reverb(choir_layer(root, sec, inhale, exhale), wet=0.6) * (c_level / 0.5))
        elif chant == "throat":
            layers.append(hall_reverb(throat_layer(root, sec, inhale, exhale), wet=0.45) * (c_level / 0.5))
        layers.append(tone_and_noise(sec, carrier, beat or 1, 0.35 if beat else 0.0, noise, n_level))
        write_mp3(mix(*layers) * 0.4 * ramp, f"mode_{name}")
        print("wrote", name)


if __name__ == "__main__":
    main()
