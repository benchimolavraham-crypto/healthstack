# Voice samples

Short samples for choosing Stillwave's guide voice. Every file reads the same text:

> Let yourself rest here... there's nothing you need to do. And with each breath out... you can let your body grow a little heavier... a little softer.

All files are mono 128 kbps MP3, loudness-normalised the same way as the app's audio (`loudnorm I=-19`).

| File | Model | Voice | License (commercial use) |
|---|---|---|---|
| `kokoro_af_heart.mp3` | Kokoro-82M | af_heart (American) | Apache-2.0 (yes) |
| `kokoro_af_bella.mp3` | Kokoro-82M | af_bella (American) | Apache-2.0 (yes) |
| `kokoro_af_nicole.mp3` | Kokoro-82M | af_nicole (American) | Apache-2.0 (yes) |
| `kokoro_af_sky.mp3` | Kokoro-82M | af_sky (American) | Apache-2.0 (yes) |
| `kokoro_af_aoede.mp3` | Kokoro-82M | af_aoede (American) | Apache-2.0 (yes) |
| `kokoro_af_kore.mp3` | Kokoro-82M | af_kore (American) | Apache-2.0 (yes) |
| `kokoro_bf_emma.mp3` | Kokoro-82M | bf_emma (British) | Apache-2.0 (yes) |
| `kokoro_bf_isabella.mp3` | Kokoro-82M | bf_isabella (British) | Apache-2.0 (yes) |
| `chatterbox_default.mp3` | Chatterbox (Resemble AI) | built-in default voice | MIT (yes) |

Settings:
- Kokoro: speed 0.85, rendered with `render_voice.py`'s `render_line`, so each "..." is the same explicit pause the app's audio uses.
- Chatterbox: default voice, `exaggeration=0.3`, `cfg_weight=0.3`, which gives a slower, calmer read. The model decides its own pauses. Chatterbox embeds an inaudible Perth watermark in everything it generates.

Not included:
- Orpheus TTS ("tara"): a 3B-parameter model, too heavy to run on this CPU-only build machine in reasonable time.
- F5-TTS and Coqui XTTS: their weights are licensed for non-commercial use only.
