# How the guidance is written

Stillwave's scripts are original text. They are not copied from any teacher, app or
recording, but they deliberately use the *techniques* that skilled guides across several
traditions have in common. This file lists those techniques and where each one appears,
so the scripts can be edited without losing what makes them work.

The source of truth is `tools/scripts_source.py`; running it regenerates
`Stillwave/Resources/Scripts.json`, which the app and the voice renderer both read.

## Techniques

| Technique | Where it comes from | What it sounds like | Used in |
| --- | --- | --- | --- |
| **Permissive language** | Ericksonian hypnosis | "You might notice…", "if you like…", "there's no right way". Nothing to fail at, nothing to resist. | Every mode |
| **Pacing, then leading** | Ericksonian hypnosis | First describe what is already true (the weight of the body, the sounds in the room), then suggest the next small step ("…and with each breath out, a little more"). | Openings |
| **Using distractions** | Ericksonian hypnosis, MBSR | Sounds and wandering thoughts become part of the practice instead of something to fight. | Openings, Meditate |
| **Body rotation** | Yoga Nidra | A quick, named tour of the body, right side then left, which keeps the mind lightly busy and lets it settle. | Sleep |
| **Heaviness and warmth** | Autogenic training | Simple repeated images of a heavy, warm body. | Sleep |
| **Breath counting backwards** | Yoga Nidra, hypnotic deepeners | Counting down with the out-breath; losing count is welcomed. | Sleep |
| **Descent imagery (deepener)** | Hypnosis | A leaf sinking through still water, or a staircase down: "deeper with each step". | Sleep, Deep Relaxation |
| **Cognitive shuffle** | Serial diverse imagining (Beaudoin) | Slow, unrelated, neutral objects to imagine, like the drifting images of falling asleep. | Sleep (longer sessions) |
| **Tense and release** | Progressive muscle relaxation (Jacobson) | Briefly tense a muscle group, then let go and notice the difference. | Deep Relaxation |
| **Safe place** | Guided imagery | A place of your own choosing, explored through every sense. | Deep Relaxation |
| **Opposites** | Yoga Nidra | Alternate sensations (heavy and light, warm and cool) to deepen absorption. | Deep Relaxation |
| **Counted return** | Hypnosis | Counting up from one to five, with energy returning, so you get up clear-headed. Never used for sleep. | Deep Relaxation |
| **Noting** | Insight meditation | A soft mental label ("thinking", "hearing") before returning to the breath. | Meditate |
| **Open awareness** | Mindfulness | Widen attention from the breath to everything that appears. | Meditate |
| **Kindness phrases** | Loving-kindness (metta) | Short, simple wishes, first for yourself. | Meditate |
| **Physiological sigh** | Balban et al. 2023 | Two inhales through the nose, one long exhale. | Stress Relief |
| **Sensory grounding** | Clinical grounding practice (a softer 5-4-3-2-1) | Notice a few things you can see, feel and hear. | Stress Relief |
| **Long exhale** | Slow-breathing research | Out-breath longer than in-breath. | Stress Relief |
| **RAIN** | Mindfulness (Recognise, Allow, Investigate, Nurture) | Meeting a difficult feeling step by step. | Stress Relief |
| **Sparse check-ins** | Focus practice | One short line every few minutes, then silence. | Focus |

## Delivery

* **Slow, with real silence.** Lines are short; `...` marks a pause inside a line, and
  each line is followed by a longer silence. The app stretches the middle silences in
  long sessions, the way a live guide gradually speaks less.
* **Repetition with small variation.** Key words return ("heavy", "soft", "deeper")
  so the listener can stop paying close attention.
* **Present tense, second person, no commands that can fail.** "Let…", "allow…",
  "you might…".
* **Sleep ends in silence.** No wake-up, no final bell; the voice grows a little softer
  across a sleep session.

## Editing checklist

1. Edit `tools/scripts_source.py`, then run it.
2. Keep each line one or two breaths long. Put pauses inside a line as `...`.
3. Re-render the voices (`tools/render_voice.py`). Only changed lines are re-rendered,
   and any line without a matching recording is read by the iPhone voice.
