import SwiftUI

enum EvidenceLevel: String {
    case established, promising, mixed, speculative, notImplemented

    var title: String {
        switch self {
        case .established: return "Established"
        case .promising: return "Promising"
        case .mixed: return "Mixed / weak"
        case .speculative: return "Speculative"
        case .notImplemented: return "Not implemented"
        }
    }

    var color: Color {
        switch self {
        case .established: return Color(red: 0.55, green: 0.85, blue: 0.65)
        case .promising: return Color(red: 0.60, green: 0.78, blue: 1.0)
        case .mixed: return Color(red: 1.0, green: 0.80, blue: 0.45)
        case .speculative: return Color(red: 1.0, green: 0.60, blue: 0.50)
        case .notImplemented: return Color(red: 0.75, green: 0.75, blue: 0.80)
        }
    }
}

struct EvidenceTopic: Identifiable {
    let id = UUID()
    let title: String
    let level: EvidenceLevel
    let summary: String
    let inApp: String
    let references: [String]
}

/// A condensed version of SCIENCE.md in the repository.
enum EvidenceLibrary {
    static let topics: [EvidenceTopic] = [
        EvidenceTopic(
            title: "Mindfulness meditation for stress",
            level: .established,
            summary: "A JHU/AHRQ meta-analysis of 47 randomised trials found mindfulness programmes produce small-to-moderate improvements in anxiety, depression and pain. There was no evidence they outperform other active treatments such as exercise or behavioural therapy.",
            inApp: "Meditate and Stress Relief use breath-focused attention with gentle redirection: the core of the evaluated programmes. A phone session is not the same as an 8-week course.",
            references: [
                "Goyal M. et al. (2014). Meditation programs for psychological stress and well-being. JAMA Internal Medicine 174(3):357–368.",
            ]
        ),
        EvidenceTopic(
            title: "Slow, paced breathing",
            level: .promising,
            summary: "Breathing at roughly 6 breaths per minute or slower reliably increases heart-rate variability and is associated with greater calm in short-term studies. A 2023 randomised trial found five minutes a day of exhale-focused 'cyclic sighing' improved mood and lowered respiratory rate more than mindfulness meditation over one month.",
            inApp: "Every session has a breathing pacer (4·6, 4·8, 5·5 or box breathing). Stress Relief opens with cyclic sighs.",
            references: [
                "Zaccaro A. et al. (2018). How breath-control can change your life. Frontiers in Human Neuroscience 12:353.",
                "Balban M.Y. et al. (2023). Brief structured respiration practices enhance mood and reduce physiological arousal. Cell Reports Medicine 4(1):100895.",
            ]
        ),
        EvidenceTopic(
            title: "Relaxation techniques for sleep",
            level: .promising,
            summary: "Progressive muscle relaxation, body scans and similar techniques are components of cognitive behavioural therapy for insomnia (CBT-I), the first-line treatment. On their own, relaxation therapies receive a conditional recommendation from the American Academy of Sleep Medicine.",
            inApp: "Sleep uses a body scan; Deep Relaxation uses gentle tense-and-release plus imagery. If you have persistent insomnia, CBT-I with a clinician is better supported than any app.",
            references: [
                "Edinger J.D. et al. (2021). Behavioral and psychological treatments for chronic insomnia disorder in adults: an AASM clinical practice guideline. Journal of Clinical Sleep Medicine 17(2):255–262.",
            ]
        ),
        EvidenceTopic(
            title: "Binaural beats",
            level: .mixed,
            summary: "A 2019 meta-analysis (22 studies) found a medium overall effect on anxiety, some cognitive tasks and pain perception (g ≈ 0.45), but the studies were small and varied. A 2023 systematic review of EEG studies found that only 5 of 14 supported the idea that binaural beats 'entrain' brainwaves; 8 contradicted it.",
            inApp: "Offered as an optional tone with honest labels. The 'delta / theta / alpha / beta' names describe the beat frequency only; they don't promise a brain state. Binaural beats require headphones.",
            references: [
                "Garcia-Argibay M., Santed M.A., Reales J.M. (2019). Efficacy of binaural auditory beats in cognition, anxiety, and pain perception: a meta-analysis. Psychological Research 83(2):357–372.",
                "Ingendoh R.M., Posny E.S., Heine A. (2023). Binaural beats to entrain the brain? A systematic review. PLOS ONE 18(5):e0286023.",
            ]
        ),
        EvidenceTopic(
            title: "White, pink and brown noise for sleep",
            level: .mixed,
            summary: "A systematic review rated the evidence that continuous noise improves sleep as very low quality; results ranged from helpful to disruptive. Noise can usefully mask irregular environmental sounds. Precisely timed pink-noise bursts during deep sleep can enhance slow waves, but only with real-time EEG, which a phone can't do.",
            inApp: "Noise is optional, generated on-device, and fades out at the end of sleep sessions rather than playing all night. Keep it quiet.",
            references: [
                "Riedy S.M. et al. (2021). Noise as a sleep aid: a systematic review. Sleep Medicine Reviews 55:101385.",
                "Ngo H.-V.V. et al. (2013). Auditory closed-loop stimulation of the sleep slow oscillation enhances memory. Neuron 78(3):545–553.",
            ]
        ),
        EvidenceTopic(
            title: "Music for sleep and relaxation",
            level: .established,
            summary: "A 2022 Cochrane review of 13 trials (1,007 adults) found moderate-certainty evidence that listening to music at bedtime improves self-rated sleep quality, by about one standard deviation. Sleep music is typically slow, quiet, instrumental and predictable.",
            inApp: "Music is generated live on the iPhone: slow, consonant chords that drift every 15–28 seconds, sparse soft melody, singing bowls or a drone, through a hall reverb. Sleep uses a darker, sparser variant.",
            references: [
                "Jespersen K.V. et al. (2022). Listening to music for insomnia in adults. Cochrane Database of Systematic Reviews CD010459.",
                "Scarratt R.J. et al. (2023). The audio features of sleep music. PLOS ONE 18(1):e0278813.",
            ]
        ),
        EvidenceTopic(
            title: "Hypnotic suggestion and guided imagery",
            level: .promising,
            summary: "Hypnosis reduced anxiety more than control conditions in a 2019 meta-analysis. In a sleep-lab study, a recorded 'sink deeper' suggestion increased deep sleep by about 81%, but only in highly suggestible people.",
            inApp: "The scripts are original and use techniques shared by skilled guides: permissive language, pacing then leading, counted deepeners, Yoga Nidra body rotation and imagery. They are relaxation scripts, not hypnotherapy.",
            references: [
                "Valentine K.E. et al. (2019). The efficacy of hypnosis as a treatment for anxiety: a meta-analysis. IJCEH 67(3):336–363.",
                "Cordi M.J., Schlarb A.A., Rasch B. (2014). Deepening sleep by hypnotic suggestion. SLEEP 37(6):1143–1152.",
            ]
        ),
        EvidenceTopic(
            title: "Rhythmic drumming and trance",
            level: .speculative,
            summary: "In an fMRI study of 15 experienced shamanic practitioners, steady drumming at about 4 beats per second during trance changed how brain networks connected and decoupled hearing from attention. Studies in beginners are few.",
            inApp: "The Shamanic beat (and the Trance drum music style) plays a soft pulse at about 3.9 beats per second. It's offered as an experience, not a proven method, and is not available for Sleep.",
            references: [
                "Hove M.J. et al. (2016). Brain network reconfiguration and perceptual decoupling during an absorptive state of consciousness. Cerebral Cortex 26(7):3116–3124.",
            ]
        ),
        EvidenceTopic(
            title: "Beat, chant and frequency choices",
            level: .mixed,
            summary: "Faster music raises breathing and heart rate; slow music and pauses lower them. Lyrics and speech distract from thinking, while wordless music has little effect. Binaural beats show a small-to-moderate average effect on anxiety, but don't reliably 'tune' brainwaves; beats that slowly change may help more than fixed ones.",
            inApp: "Each mode picks a fitting beat (a slowing heartbeat for Sleep, the ~4/s drum for Meditate, a slow groove for Stress relief and Focus) and a wordless chant sung on the out-breath (none for Focus). Binaural beats move through each session: they glide in from 10 Hz, rise and fall slowly, and (except for Sleep) come back up at the end. Carriers stay low for comfort. Solfeggio tones aren't offered: there's no evidence for them.",
            references: [
                "Bernardi L., Porta C., Sleight P. (2006). Cardiovascular, cerebrovascular, and respiratory changes induced by different types of music in musicians and non-musicians: the importance of silence. Heart 92(4):445–452.",
                "Garcia-Argibay M., Santed M.A., Reales J.M. (2019). Efficacy of binaural auditory beats in cognition, anxiety, and pain perception: a meta-analysis. Psychological Research 83:357–372.",
                "Ingendoh R.M., Posny E.S., Heine A. (2023). Binaural beats to entrain the brain? A systematic review. PLOS ONE 18(5):e0286023.",
                "Licklider J.C.R., Webster J.C., Hedlun J.M. (1950). On the frequency limits of binaural beats. Journal of the Acoustical Society of America 22:468–473.",
            ]
        ),
        EvidenceTopic(
            title: "Yoga Nidra and cognitive shuffling",
            level: .mixed,
            summary: "Small studies of Yoga Nidra report benefits for stress and sleep, but quality is mixed. Cognitive shuffling (imagining a slow series of unrelated objects) has only early, conference-level evidence.",
            inApp: "Sleep uses a Yoga-Nidra-style body rotation and, in longer sessions, a short cognitive-shuffle sequence.",
            references: [
                "Exploring the uses of yoga nidra: an integrative review (2023). Journal of Nursing Scholarship.",
                "Beaudoin L.P., Digdon N. et al. (2016). Serial diverse imagining. SLEEP conference poster.",
            ]
        ),
        EvidenceTopic(
            title: "Light before bed",
            level: .established,
            summary: "Evening light, particularly bright and blue-rich light, suppresses melatonin and can delay sleep. Room light before bedtime shortened melatonin duration in a controlled study, and reading on a light-emitting device delayed sleepiness compared with a printed book.",
            inApp: "Light effects are dim by default, fade to dark, and the setup suggests the warm screen glow instead of the white LED for Sleep.",
            references: [
                "Gooley J.J. et al. (2011). Exposure to room light before bedtime suppresses melatonin onset and shortens melatonin duration in humans. J Clin Endocrinol Metab 96(3):E463–E472.",
                "Chang A.-M. et al. (2015). Evening use of light-emitting eReaders negatively affects sleep, circadian timing, and next-morning alertness. PNAS 112(4):1232–1237.",
            ]
        ),
        EvidenceTopic(
            title: "Stroboscopic flicker (Lumenate-style)",
            level: .notImplemented,
            summary: "Flicker at roughly 3–20 Hz, viewed with eyes closed, reliably produces vivid geometric visual effects and some reported changes in emotion and awareness, with the strongest effects near 10 Hz. Claims of lasting therapeutic benefit have not been established, and the research is small and partly industry-funded. The same frequencies fall in the band that provokes photosensitive seizures (3–60 Hz, especially 15–20 Hz).",
            inApp: "Not implemented. Stillwave's light never changes faster than one smooth cycle every 5 seconds (0.2 Hz), well below the WCAG limit of three flashes per second.",
            references: [
                "Bartossek M.T., Kemmerer J., Schmidt T.T. (2021). Altered states phenomena induced by visual flicker light stimulation. PLOS ONE 16(7):e0253779.",
                "Montgomery C., Amaya I.A., Schmidt T.T. (2024). Flicker light stimulation enhances the emotional response to music. Frontiers in Psychology 15:1325499.",
                "Fisher R.S. et al. (2022). Visually sensitive seizures: an updated review by the Epilepsy Foundation. Epilepsia 63(4):739–768.",
            ]
        ),
        EvidenceTopic(
            title: "40 Hz 'gamma' stimulation",
            level: .speculative,
            summary: "40 Hz light and sound reduced Alzheimer's-related pathology in mice. Human studies are small and early; efficacy has not been confirmed in large randomised trials.",
            inApp: "No 40 Hz light: that flicker rate can trigger seizures. A 40 Hz binaural beat (sound only) is available as a preset, with a note that results are mixed.",
            references: [
                "Iaccarino H.F. et al. (2016). Gamma frequency entrainment attenuates amyloid load and modifies microglia. Nature 540:230–235.",
            ]
        ),
        EvidenceTopic(
            title: "Meditation can be uncomfortable",
            level: .established,
            summary: "Interviews after an 8-week mindfulness programme found transient unpleasant experiences (such as anxiety or re-experiencing difficult memories) were common, and about 6% had effects lasting more than a month, at rates similar to other psychological treatments.",
            inApp: "Scripts invite rather than demand, and you can stop at any moment. If practice makes you feel worse, pause it and consider talking to a professional.",
            references: [
                "Britton W.B. et al. (2021). Defining and measuring meditation-related adverse effects in mindfulness-based programs. Clinical Psychological Science 9(6).",
            ]
        ),
    ]
}
