# Voice samples, round 2 (female voices)

This round looks for a softer, more human-sounding female guide voice than the Kokoro voices in round 1. Every file reads the same text:

> Let yourself rest here... there's nothing you need to do. And with each breath out... you can let your body grow a little heavier... a little softer.

The text, including each "...", went to every model unchanged. None of these models produces a set-length pause for "..."; each one decides its own pauses, usually something between a comma and a full stop. All files are mono, 48 kHz, 128 kbps MP3, loudness-normalised with `loudnorm I=-19` like round 1. No voice cloning was used, and no recording of a real person was used anywhere.

Every file was transcribed back with Whisper (base.en), and all 13 read the full sentence correctly.

## Files

| File | Model | Voice | Licence (commercial use) | Render time (wall / CPU seconds) | Audio length |
|---|---|---|---|---|---|
| `qwen3tts_serena.mp3` | Qwen3-TTS-12Hz-1.7B-CustomVoice | Serena ("warm, gentle young female", native Chinese) | Apache-2.0 (yes) | 69 / 268 | 12.4 s |
| `qwen3tts_vivian.mp3` | Qwen3-TTS-12Hz-1.7B-CustomVoice | Vivian ("bright, slightly edgy young female", native Chinese) | Apache-2.0 (yes) | 369 / 876* | 16.2 s |
| `qwen3tts_ono_anna.mp3` | Qwen3-TTS-12Hz-1.7B-CustomVoice | Ono_Anna ("playful, light", native Japanese) | Apache-2.0 (yes) | 108 / 358* | 11.9 s |
| `qwen3tts_sohee.mp3` | Qwen3-TTS-12Hz-1.7B-CustomVoice | Sohee ("warm, rich emotion", native Korean) | Apache-2.0 (yes) | 80 / 315 | 13.1 s |
| `qwen3tts_voicedesign.mp3` | Qwen3-TTS-12Hz-1.7B-VoiceDesign | voice designed from a text description (below) | Apache-2.0 (yes) | 73 / 280 | 11.8 s |
| `ming3tts_us_emma.mp3` | Ming-3.0-tts-0.5B | US_Emma (built-in, American) | MIT (yes) | 49 / 194 | 8.5 s |
| `ming3tts_uk_charlotte.mp3` | Ming-3.0-tts-0.5B | UK_Charlotte (built-in, British) | MIT (yes) | 49 / 196 | 9.2 s |
| `ming3tts_freeform.mp3` | Ming-3.0-tts-0.5B | no preset voice; the voice comes from the style instruction | MIT (yes) | 41 / 162 | 8.4 s |
| `orpheus_tara.mp3` | Orpheus 3B 0.1 ft (Q4_K_M GGUF) | tara | Apache-2.0 card + Llama 3.2 Community Licence (yes, see caveats) | 113 / 445 | 11.0 s |
| `orpheus_leah.mp3` | Orpheus 3B 0.1 ft (Q4_K_M GGUF) | leah | same | 102 / 401 | 10.9 s |
| `orpheus_jess.mp3` | Orpheus 3B 0.1 ft (Q4_K_M GGUF) | jess | same | 90 / 357 | 9.5 s |
| `orpheus_mia.mp3` | Orpheus 3B 0.1 ft (Q4_K_M GGUF) | mia | same | 90 / 356 | 9.8 s |
| `chatterbox_default_slow.mp3` | Chatterbox (Resemble AI) | built-in default voice | MIT (yes) | 40 / 121 | 7.4 s |

Times are for the whole sample (2 sentences, 27 words) on a 4-core CPU with no GPU, model already loaded. \*Vivian and Ono_Anna were rendered while a compile job was running on the same machine, so their times are inflated; expect about 70–80 s, like the other Qwen voices.

## Settings

- **Qwen3-TTS CustomVoice (1.7B):** `language="English"` and the instruction "Soft, slow, calm, warm and gentle, like a meditation guide speaking close to the microphone. Unhurried pace with relaxed pauses." The 0.6B model is faster, but it does not accept style instructions, so I used the 1.7B model. It ran in float32 on CPU. The preset voices that sound native in English are all male (Ryan, Aiden), so all four female presets here are non-native speakers reading English.
- **Qwen3-TTS VoiceDesign (1.7B):** this model invents a voice from a description and does not clone anyone. The description was: "A warm, soft-spoken adult woman in her thirties with a natural American accent. Gentle, slightly breathy, low-to-mid pitch, speaking slowly and calmly like a meditation and sleep guide, close to the microphone, with relaxed, unhurried pauses." The output varies from run to run. To keep this exact voice for a full render, use the clip as the model's own reference (Qwen's documented "design, then reuse" workflow).
- **Ming-3.0-tts 0.5B:** inference code is from github.com/inclusionAI/Ming-3.0-tts. US_Emma and UK_Charlotte are its two English female voices, used through the `IP` task with `use_zero_spk_emb=True`. The freeform sample uses the `FREEFORM` task with the instruction "Speak as a soft, warm, calm female meditation guide, slowly and gently, close to the microphone, with relaxed pauses." Its other settings are the defaults: cfg 2.0, sigma 0.25, text normalisation off. The repository's code expects a CUDA GPU in bfloat16, so I ran the model in float32 on CPU and made a one-line dtype fix in `modeling_bailingmm.py`. Ming reads faster than the others (about 8.5 s for this text).
- **Orpheus:** used `isaiahbjork/orpheus-3b-0.1-ft-Q4_K_M-GGUF` through llama-cpp-python (4 threads) and the SNAC 24 kHz decoder (`hubertsiuzdak/snac_24khz`, MIT), with the prompt `<|audio|>{voice}: {text}<|eot_id|>`, temperature 0.6, top_p 0.9 and repeat_penalty 1.1. Orpheus also understands emotive tags such as `<sigh>`, which these samples don't use.
- **Chatterbox:** built-in default voice, no reference audio, with `exaggeration=0.25`, `cfg_weight=0.2` and `temperature=0.6`. The first try failed to load the `resemble-perth` watermarker because newer setuptools no longer ships `pkg_resources`; pinning `setuptools<81` fixed it. Chatterbox embeds an inaudible Perth watermark in everything it generates.

## Licence notes

- Qwen3-TTS: Apache-2.0 on both Hugging Face model cards, covering the weights. Nothing restricts the output.
- Ming-3.0-tts 0.5B: MIT on the model card and in the LICENSE files of both the weights and the code. The card asks users not to impersonate real people. Its Chinese built-in voice list includes some named after cartoon characters; none of those were used.
- Orpheus: the canopylabs model card is tagged Apache-2.0, but the model is fine-tuned from Llama 3.2 3B, so the Llama 3.2 Community Licence also applies. That allows commercial use, but it requires a "Built with Llama" notice, a copy of the licence and compliance with Meta's acceptable-use policy, and services with more than 700M monthly users need a separate licence. The original canopylabs repository requires accepting terms before downloading. I used a public GGUF conversion of it.
- Chatterbox: MIT (the output carries the Perth watermark, see above).

## Not included

- Qwen3-TTS 0.6B CustomVoice: it can't take style instructions, and the 1.7B model was fast enough on CPU.
- F5-TTS, XTTS, Fish Speech/OpenAudio, Spark-TTS, IndexTTS and Kitten TTS were excluded on purpose (licence terms).
