# The science behind Stillwave, and its limits

This document summarises the research relevant to each feature. It separates what is
reasonably established from what is mixed or speculative, and explains how each finding
shaped the app. It's a practical review for a personal project, not a formal systematic
review. Effect sizes and conclusions come from the cited papers' abstracts and summaries;
read the originals before relying on any figure.

**Evidence tiers used below**

| Tier | Meaning |
| --- | --- |
| **Established** | Several randomised trials or meta-analyses agree. The effect may still be modest. |
| **Promising** | Consistent mechanistic or short-term trial data, but few long-term or large trials. |
| **Mixed / weak** | Studies conflict, or reviews rate the evidence quality as low. |
| **Speculative** | Mainly animal, anecdotal or pilot data. |

---

## 1. Meditation and mindfulness: Established (modest effects)

* **Goyal et al. 2014, *JAMA Internal Medicine*** (47 RCTs, ~3,500 participants):
  mindfulness programmes gave small-to-moderate improvements in anxiety, depression and
  pain. There was low or insufficient evidence for effects on positive mood, attention,
  sleep or weight. There was no evidence that meditation outperformed active treatments
  such as exercise, medication or behavioural therapy. Evidence for mantra-based
  programmes was weak.
* **Britton et al. 2021, *Clinical Psychological Science*:** after an 8-week MBCT
  programme, 58% of participants reported at least one meditation-related adverse effect
  and 37% reported effects that affected functioning, mostly transient. About 6% had
  effects lasting more than a month, at rates similar to other psychological treatments.

**Design impact.** The Meditate and Stress Relief scripts use breath-anchored attention
with non-judgemental redirection ("notice where it went, and gently come back"), which is
the common core of the evaluated programmes. The app makes no claim to replace an 8-week
course or therapy. Scripts invite rather than instruct, every session can be stopped
instantly, and the safety page acknowledges that practice can sometimes feel worse.

## 2. Slow, paced breathing: Promising

* **Zaccaro et al. 2018, *Frontiers in Human Neuroscience*** (systematic review):
  breathing below 10 breaths per minute is associated with increased heart-rate
  variability, greater parasympathetic activity, and lower self-reported anxiety and
  arousal in healthy people. The proposed mechanisms are still debated.
* **Balban et al. 2023, *Cell Reports Medicine*** (remote RCT, n = 111, one month,
  5 min/day): exhale-emphasised **cyclic sighing** improved positive affect and reduced
  respiratory rate more than mindfulness meditation. Box breathing and cyclic
  hyperventilation also reduced anxiety. The trial was small and short.

**Design impact.** Every session has a breathing pacer: Relaxed 4·6 (6/min), Sleep 4·8
(5/min), Resonance 5·5 (6/min) or Box 4·4·4·4. The orb and any light follow it, using a
raised-cosine curve rather than steps. Stress Relief opens with three cyclic sighs.

## 3. Relaxation for sleep: Promising (as part of CBT-I)

* **Edinger et al. 2021, AASM clinical practice guideline, *J Clin Sleep Med*:**
  multicomponent CBT-I is strongly recommended for chronic insomnia. Relaxation therapy
  on its own receives a *conditional* recommendation.
* Progressive muscle relaxation and body-scan techniques are standard CBT-I components.

**Design impact.** Sleep uses a downward body scan. Deep Relaxation uses gentle
tense-and-release followed by guided imagery, with an instruction never to tense to the
point of pain. The app suggests CBT-I for persistent insomnia.

## 4. Binaural beats: Mixed

Binaural beats are created when each ear hears a slightly different pure tone (for
example 200 Hz and 206 Hz). The brainstem perceives a 6 Hz "beat" that exists in neither
ear. The beat only exists with headphones.

* **Garcia-Argibay, Santed & Reales 2019, *Psychological Research*** (meta-analysis,
  22 studies, 35 effect sizes): a medium overall effect (g ≈ 0.45) on anxiety, some
  cognitive measures and pain perception. Effects depended on frequency, exposure time,
  and whether exposure came before the task. Later commentary notes that the pain
  analysis rested on very few surgical studies.
* **Ingendoh, Posny & Heine 2023, *PLOS ONE*** (systematic review of EEG studies,
  n = 14): 5 studies supported the "brainwave entrainment" hypothesis, 8 contradicted
  it, and 1 was mixed. The authors highlight inconsistent methods and outcomes.

**What is established:** the perceptual phenomenon itself. **What isn't:** that a given
beat frequency reliably pushes the brain into the matching EEG band, or produces a
specific mental state.

**Design impact.** Binaural beats are optional. The delta/theta/alpha/beta labels are
described as the *beat frequency range*, not a promised brain state. The UI says
headphones are required and shows a reminder if none are connected. The beat range is
limited to 1–30 Hz, and tone levels are low.

## 5. White, pink and brown noise: Mixed

* **Riedy et al. 2021, *Sleep Medicine Reviews*** (systematic review): the quality of
  evidence that *continuous* broadband noise improves sleep was rated **very low** under
  GRADE. Results ranged from improvement to disruption, and the authors cautioned about
  possible effects on sleep and hearing.
* **Capezuti et al. 2022, *J Clin Sleep Med*** (auditory stimulation and sleep): more
  positive findings for pink noise than white noise, but the studies were heterogeneous.
* **Ngo et al. 2013, *Neuron*:** short pink-noise bursts delivered **in phase with sleep
  slow oscillations, detected by real-time EEG**, enhanced slow waves and overnight memory
  retention. Out-of-phase stimulation did not. This closed-loop method can't be done with
  a phone alone.

**Design impact.** Noise is offered for comfort and to mask irregular environmental
sounds, not as a treatment. Pink, brown and white noise are level-matched. Sleep sessions
**fade to silence and stop** rather than playing all night, which follows the hearing
caution. Closed-loop stimulation is not implemented and is not imitated.

## 6. Light and sleep: Established

* **Gooley et al. 2011, *J Clin Endocrinol Metab*:** ordinary room light before bedtime
  suppressed melatonin onset and shortened melatonin duration compared with dim light.
* **Chang et al. 2015, *PNAS*:** reading on a light-emitting e-reader before bed delayed
  sleepiness, melatonin and circadian timing, and reduced next-morning alertness, compared
  with a printed book.

**Design impact.** All light is dim by default and fades to darkness. The flashlight is a
cool-white LED, so the setup screen recommends **screen glow** (warm, mode-tinted, low
opacity) for Sleep and reminds users that bright white light can delay sleep.

## 7. Stroboscopic flicker (Lumenate-style): Not implemented

Apps such as Lumenate flash the phone's torch at a rhythmic rate while the user keeps
their eyes closed, to produce visual patterns and an "altered state".

* **Bartossek, Kemmerer & Schmidt 2021, *PLOS ONE*** (n = 24, 3 Hz and 10 Hz flicker):
  vivid, simple geometric hallucinations, strongest at 10 Hz. Participants rated their
  intensity as comparable to some psychedelic experiences on standard questionnaires.
* **Montgomery, Amaya & Schmidt 2024, *Frontiers in Psychology*** (n = 20): flicker
  increased emotional responses to music. The authors disclosed an unrestricted donation
  from Lumenate Growth Ltd. to their university.
* A 2025 re-analysis (Beauté et al., arXiv preprint) argues that fixed-frequency flicker
  mainly produces **specific visual phenomena and vigilance changes**, rather than a
  broad altered state of consciousness.
* There are **no robust trials showing lasting benefits** for stress, sleep or wellbeing.

**Seizure risk.** Fisher et al. (Epilepsia 2005; updated 2022) put the risk zone for
visually provoked seizures at flashes of about **3–60 Hz (most provocative ~15–25 Hz)**
that are bright and cover a meaningful part of the visual field. Seizures from light
occur in roughly 1 in 4,000 people aged 5–24, sometimes in people with no prior
diagnosis. WCAG 2.3.1 treats **more than three flashes per second** as hazardous. Flicker
apps operate inside or next to this band.

**Design impact.** Stillwave implements no stroboscopic or flicker protocol. Its light
effects are bounded by `LightSafety`:

| Limit | Value | Why |
| --- | --- | --- |
| Maximum modulation rate | 0.2 Hz (one cycle per 5 s) | 15× below the WCAG 3 Hz threshold |
| Waveform | Raised cosine, depth ≤ 60%, slew-rate limited | No abrupt on/off transitions, so no "flash" |
| Torch brightness | User cap ≤ 50%, default 20% | Comfort, heat and glare |
| Continuous torch time | ≤ 30 min (default 15) | Heat and battery |
| Thermal | Off at *serious* or *critical*; half brightness at *fair* | Device protection |
| Battery | Off below 15% unless charging | Prevents a dead phone overnight |
| Lifecycle | Off when the app is backgrounded or locked, paused, stopped or finished | Fail-safe |
| Consent | Photosensitivity warning with contraindications, required once | Informed use |

## 8. 40 Hz "gamma" stimulation: Speculative

* **Iaccarino et al. 2016, *Nature*:** 40 Hz light flicker reduced amyloid load in mouse
  models of Alzheimer's disease.
* Human studies are small pilots. Reviews (2022–2026) describe 40 Hz stimulation as
  feasible and well tolerated, with efficacy unconfirmed pending large RCTs.

**Design impact.** No 40 Hz *light*: flicker at that rate is inside the photosensitive
band. A 40 Hz *binaural beat* (sound only) is offered as the "Gamma 40" preset for
people who want it, with a note that results for attention are mixed and that it is not a
treatment for anything.

## 9. Hearing safety

Prolonged listening at high levels can cause noise-induced hearing loss, and people often
underestimate headphone volume when masking background noise. Stillwave keeps synthesis
levels low (in simulation, peak output for any single noise colour at full level is about −11 dBFS;
see `SynthCore`), reminds users to keep volume low, and fades sleep sessions to silence.

## 10. Music for relaxation and sleep: Established (moderate certainty)

* **Jespersen et al. 2022, Cochrane review:** 13 randomised trials, 1,007 adults with
  insomnia symptoms. Listening to music (typically 25–60 min at bedtime) improved
  self-rated sleep quality (PSQI mean difference −2.79 points, 95% CI −3.86 to −1.72;
  about one standard deviation). Certainty was moderate, limited mainly because
  participants knew they were getting music. Evidence on insomnia severity and time to
  fall asleep was low or very low certainty.
* **What "sleep music" sounds like:** an analysis of a large set of tracks from
  sleep playlists found them, on average, quieter, slower, lower in energy, and more often
  instrumental and acoustic than other music (Scarratt et al. 2023). Listeners report
  that predictable structure, slow tempo, soft dynamics and a lack of sudden changes
  are what help (Dickson & Schubert 2022).

**Design impact.** Music is generated live by `MusicCore`, so it never repeats and needs
no licensed recordings. The defaults follow the research profile: slow chord changes
(every 15–28 s), soft attacks, consonant major-key harmony with a gentle random walk
between related chords, no percussion, a sparse pentatonic melody, and a hall reverb.
The sleep variant is darker, slower and sparser, and fades out with everything else.
Each mode uses a different key so sessions feel distinct.

## 11. Hypnotic suggestion and guided imagery: Promising

* **Anxiety:** a meta-analysis of controlled trials found hypnosis reduced anxiety more than
  control conditions (d ≈ 0.79 at the end of treatment, ≈ 0.99 at follow-up), with a
  larger effect when combined with other psychological treatment (Valentine et al. 2019).
* **Sleep:** in a sleep-lab study, a recorded "sink deeper" hypnotic suggestion
  increased slow-wave sleep by about 81% in *highly suggestible* participants, with no
  benefit in low-suggestible participants (Cordi, Schlarb & Rasch 2014). Hypnotisability varies
  a lot between people.
* **Techniques used by experienced guides** (Ericksonian hypnosis, Yoga Nidra, MBSR
  teachers) are well documented: permissive language ("you might notice…"), pacing
  what is already true before leading, using distractions instead of fighting them,
  counted deepeners, and a counted return for sessions where you get up afterwards.

**Design impact.** The scripts are original text built on these techniques (see
`GUIDE_CRAFT.md`). They are relaxation scripts, not hypnotherapy, and they make no
therapeutic suggestions. Sleep sessions never count you back up.

## 12. Rhythmic drumming and "trance": Promising mechanism, small studies

* **Hove et al. 2016:** 15 experienced shamanic practitioners listened to steady
  drumming at about 4 beats per second while in fMRI. During self-induced trance,
  default-mode hubs (posterior cingulate) were more connected with control networks
  and auditory processing was decoupled, consistent with an absorptive, inward state.
  Participants were trained practitioners and the sample was small.
* Steady repetitive rhythm is used across many cultures for absorption, but controlled
  studies of drumming for novices are few.

**Design impact.** The **Trance drum** style plays a soft frame-drum pulse at about 3.9
beats per second over a drone, with tiny human timing variation. It is offered for
meditation-style sessions only and hidden for Sleep, because a pulse is absorbing
rather than sleep-inducing. It is presented as an experience, not a proven method.

## 13. Yoga Nidra and cognitive shuffling: Early evidence

* **Yoga Nidra** (systematic body rotation, breath counting, opposites) showed benefits
  for stress, anxiety and sleep in most of the studies included in a 2023 integrative
  review, but the studies were mostly small and of mixed quality; the review calls for
  larger, stronger trials.
* **Cognitive shuffling / serial diverse imagining** (imagining a slow series of
  unrelated, neutral objects) is designed to mimic the drifting imagery of natural
  sleep onset (Beaudoin). The evidence is a conference-level study in students; its
  developer has a commercial interest in related apps.

**Design impact.** Sleep uses a Yoga-Nidra-style body rotation followed, in longer
sessions, by a short cognitive-shuffle sequence. Both are presented as gentle
techniques, not treatments.

---

## 14. Beat, chant and beat-frequency choices

**Rhythm.** Tempo drives arousal: faster music raises breathing rate, heart rate and blood
pressure, slow music lowers them, and the pauses between pieces relax most (Bernardi
et al. 2006). Steady ~4 Hz drumming supports absorption in trained practitioners (§12).
So each mode gets a beat that fits its goal:

| Mode | Beat | Chant | Why |
|---|---|---|---|
| Sleep | Heartbeat, slowing 62 → 52 bpm, soft | Choir, soft | Slow, predictable, low-pitched; no activating pulse |
| Deep relaxation | Heartbeat | Throat drone | Very low, steady sound; nothing to follow |
| Meditate | Shamanic, ~3.9/s | Throat drone | The rhythm used in the trance study; open-eyed absorption |
| Stress relief | Slow tribal, 66 bpm | Choir | Grounding groove below resting heart rate |
| Focus | Slow tribal, quiet | Off | Vocal sound competes with thinking |

The shamanic drum is hidden for Sleep. Every layer can be changed or turned off.

**Chant.** Lyrics and background speech reliably hurt reading and verbal work, while
instrumental music has close to no effect on average. So the chants have **no words**: a
women's choir on open vowels, and a deep throat-singing-style drone with a whistled
overtone melody. Phrases are sung on the out-breath, so the voice itself paces the breath,
and every fourth breath is left silent. Chanting "Om" lowered anxiety in small studies;
throat singing itself has not been studied for relaxation, so it is offered as an
experience, not a method. The chant drops well back whenever the guide speaks.

**Beat frequencies.** Presets cover each band (Delta 2, Theta 6, Alpha 10, Beta 16,
Gamma 40 Hz), and each shows a one-line, honest note on its evidence. Meta-analysis finds
a small-to-moderate effect of binaural beats on anxiety (Garcia-Argibay et al. 2019), but
reviews do not support the idea that they "entrain" brainwaves (Ingendoh et al. 2023).
A 2024 study found delta beats that *descend* over time helped people fall asleep faster
than a sham tone, so by default the beat follows a **journey**:

* It glides from a relaxed 10 Hz to the chosen value over the first third of the session
  (at most 10 minutes).
* It then rises and falls slowly around that value (±10–20%, one wave every 4–5 minutes).
  The brain habituates to unchanging sounds; a slow change keeps the beat noticeable
  without becoming busy.
* For Meditate, Deep relaxation and Stress relief it rises back to 10 Hz over the last
  minutes (at most 5), so people finish clear-headed rather than groggy.
* Sleep instead keeps drifting slightly lower and never comes back up; Focus sways around
  beta and stays there.

No study has compared these exact curves; they combine the descending-beat result with
habituation and a gentle exit. The journey can be turned off for a steady tone. Carriers stay low
(170–240 Hz): beats are hard to hear above about 1,000 Hz (Licklider et al. 1950) and low
tones are more comfortable. "Solfeggio" frequencies such as 432 or 528 Hz have no
scientific support and are not offered.

## References

1. Goyal M, et al. Meditation programs for psychological stress and well-being: a
   systematic review and meta-analysis. *JAMA Intern Med.* 2014;174(3):357–368.
   <https://pubmed.ncbi.nlm.nih.gov/24395196/>
2. Britton WB, Lindahl JR, Cooper DJ, Canby NK, Palitsky R. Defining and measuring
   meditation-related adverse effects in mindfulness-based programs. *Clin Psychol Sci.*
   2021. doi:10.1177/2167702621996340
3. Zaccaro A, et al. How breath-control can change your life: a systematic review on
   psycho-physiological correlates of slow breathing. *Front Hum Neurosci.* 2018;12:353.
   <https://pubmed.ncbi.nlm.nih.gov/30245619/>
4. Balban MY, et al. Brief structured respiration practices enhance mood and reduce
   physiological arousal. *Cell Rep Med.* 2023;4(1):100895.
   <https://pmc.ncbi.nlm.nih.gov/articles/PMC9873947/>
5. Edinger JD, et al. Behavioral and psychological treatments for chronic insomnia
   disorder in adults: an AASM clinical practice guideline. *J Clin Sleep Med.*
   2021;17(2):255–262.
6. Garcia-Argibay M, Santed MA, Reales JM. Efficacy of binaural auditory beats in
   cognition, anxiety, and pain perception: a meta-analysis. *Psychol Res.*
   2019;83(2):357–372. <https://pubmed.ncbi.nlm.nih.gov/30073406/>
7. Ingendoh RM, Posny ES, Heine A. Binaural beats to entrain the brain? A systematic
   review of the effects of binaural beat stimulation on brain oscillatory activity.
   *PLOS ONE.* 2023;18(5):e0286023. <https://pmc.ncbi.nlm.nih.gov/articles/PMC10198548/>
8. Riedy SM, Smith MG, Rocha S, Basner M. Noise as a sleep aid: a systematic review.
   *Sleep Med Rev.* 2021;55:101385. doi:10.1016/j.smrv.2020.101385
9. Capezuti E, et al. Systematic review: auditory stimulation and sleep. *J Clin Sleep
   Med.* 2022. <https://pubmed.ncbi.nlm.nih.gov/34964434/>
10. Ngo H-VV, Martinetz T, Born J, Mölle M. Auditory closed-loop stimulation of the sleep
    slow oscillation enhances memory. *Neuron.* 2013;78(3):545–553.
11. Gooley JJ, et al. Exposure to room light before bedtime suppresses melatonin onset
    and shortens melatonin duration in humans. *J Clin Endocrinol Metab.*
    2011;96(3):E463–E472.
12. Chang A-M, et al. Evening use of light-emitting eReaders negatively affects sleep,
    circadian timing, and next-morning alertness. *PNAS.* 2015;112(4):1232–1237.
13. Bartossek MT, Kemmerer J, Schmidt TT. Altered states phenomena induced by visual
    flicker light stimulation. *PLOS ONE.* 2021;16(7):e0253779.
    <https://pmc.ncbi.nlm.nih.gov/articles/PMC8248711/>
14. Montgomery C, Amaya IA, Schmidt TT. Flicker light stimulation enhances the emotional
    response to music: a comparison study to the effects of psychedelics. *Front
    Psychol.* 2024;15:1325499. <https://pmc.ncbi.nlm.nih.gov/articles/PMC10901288/>
15. Beauté R, et al. (2025). Preprint on flicker-induced altered states.
    <https://arxiv.org/abs/2502.18318>
16. Fisher RS, Harding G, Erba G, Barkley GL, Wilkins A. Photic- and pattern-induced
    seizures: a review for the Epilepsy Foundation of America Working Group.
    *Epilepsia.* 2005;46(9):1426–1441.
17. Fisher RS, et al. Visually sensitive seizures: an updated review by the Epilepsy
    Foundation. *Epilepsia.* 2022;63(4):739–768.
18. W3C. Web Content Accessibility Guidelines 2.2, Success Criterion 2.3.1: Three
    Flashes or Below Threshold. <https://www.w3.org/TR/WCAG22/#three-flashes-or-below-threshold>
19. Iaccarino HF, et al. Gamma frequency entrainment attenuates amyloid load and
    modifies microglia. *Nature.* 2016;540:230–235.
20. Jespersen KV, Pando-Naude V, Koenig J, Jennum P, Vuust P. Listening to music for
    insomnia in adults. *Cochrane Database Syst Rev.* 2022;8:CD010459.
    <https://pubmed.ncbi.nlm.nih.gov/36000763/>
21. Scarratt RJ, Heggli OA, Vuust P, Jespersen KV. The audio features of sleep music:
    universal and subgroup characteristics. *PLOS ONE.* 2023;18(1):e0278813.
22. Dickson GT, Schubert E. Musical features that aid sleep. *Musicae Scientiae.*
    2022;26(3):497–515.
23. Valentine KE, Milling LS, Clark LJ, Moriarty CL. The efficacy of hypnosis as a
    treatment for anxiety: a meta-analysis. *Int J Clin Exp Hypn.* 2019;67(3):336–363.
24. Cordi MJ, Schlarb AA, Rasch B. Deepening sleep by hypnotic suggestion. *Sleep.*
    2014;37(6):1143–1152.
25. Hove MJ, et al. Brain network reconfiguration and perceptual decoupling during an
    absorptive state of consciousness. *Cereb Cortex.* 2016;26(7):3116–3124.
26. Exploring the uses of yoga nidra: an integrative review. *J Nurs Scholarsh.* 2023.
    <https://pubmed.ncbi.nlm.nih.gov/37489597/>
27. Beaudoin LP, Digdon N, et al. Serial diverse imagining as a sleep-onset aid.
    SLEEP 2016 conference poster. <https://www.sfu.ca/~lpb/insomnia>
