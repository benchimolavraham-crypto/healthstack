import SwiftUI

enum SessionMode: String, CaseIterable, Identifiable, Codable {
    case meditate
    case sleep
    case deepRelaxation
    case stressRelief
    case focus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meditate: return "Meditate"
        case .sleep: return "Sleep"
        case .deepRelaxation: return "Deep Relaxation"
        case .stressRelief: return "Stress Relief"
        case .focus: return "Focus"
        }
    }

    var subtitle: String {
        switch self {
        case .meditate: return "Breath awareness, guided or in silence"
        case .sleep: return "Body scan that drifts into silence"
        case .deepRelaxation: return "Progressive muscle relaxation & imagery"
        case .stressRelief: return "Long exhales and grounding"
        case .focus: return "A steady sound bed with sparse check-ins"
        }
    }

    var symbol: String {
        switch self {
        case .meditate: return "leaf"
        case .sleep: return "moon.stars"
        case .deepRelaxation: return "water.waves"
        case .stressRelief: return "wind"
        case .focus: return "scope"
        }
    }

    var gradient: [Color] {
        switch self {
        case .meditate: return [Color(red: 0.45, green: 0.38, blue: 0.86), Color(red: 0.12, green: 0.09, blue: 0.30)]
        case .sleep: return [Color(red: 0.22, green: 0.29, blue: 0.62), Color(red: 0.04, green: 0.06, blue: 0.18)]
        case .deepRelaxation: return [Color(red: 0.18, green: 0.56, blue: 0.58), Color(red: 0.03, green: 0.15, blue: 0.18)]
        case .stressRelief: return [Color(red: 0.84, green: 0.50, blue: 0.47), Color(red: 0.26, green: 0.09, blue: 0.13)]
        case .focus: return [Color(red: 0.88, green: 0.68, blue: 0.36), Color(red: 0.26, green: 0.17, blue: 0.06)]
        }
    }

    var tint: Color { gradient[0] }

    var durationOptions: [Int] {
        switch self {
        case .sleep: return [10, 20, 30, 45, 60, 90]
        case .focus: return [15, 25, 45, 60, 90]
        default: return [5, 10, 15, 20, 30, 45]
        }
    }

    var defaultMinutes: Int {
        switch self {
        case .meditate: return 10
        case .sleep: return 30
        case .deepRelaxation: return 20
        case .stressRelief: return 10
        case .focus: return 25
        }
    }

    var defaultBeatHz: Double {
        switch self {
        case .meditate: return 7
        case .sleep: return 2.5
        case .deepRelaxation: return 5
        case .stressRelief: return 10
        case .focus: return 16
        }
    }

    var defaultCarrierHz: Double {
        switch self {
        case .sleep: return 170
        case .deepRelaxation: return 190
        case .focus: return 240
        default: return 210
        }
    }

    var defaultNoise: NoiseColor {
        switch self {
        case .sleep: return .brown
        case .focus: return .brown
        case .meditate: return .off
        default: return .pink
        }
    }

    var defaultNoiseLevel: Double {
        switch self {
        case .sleep: return 0.6
        case .focus: return 0.45
        default: return 0.4
        }
    }

    var defaultFadeMinutes: Double {
        switch self {
        case .sleep: return 10
        case .deepRelaxation: return 2
        case .focus: return 0.5
        default: return 1
        }
    }

    var maxFadeMinutes: Double { self == .sleep ? 30 : 5 }

    var defaultBreath: BreathPattern {
        switch self {
        case .sleep: return .sleep
        case .stressRelief: return .relaxed
        case .focus: return .resonance
        default: return .relaxed
        }
    }

    /// Sleep sessions end silently; the others close with a soft bell.
    var endsWithBell: Bool { self != .sleep }

    /// Speech is slowed a little more for sleep.
    var speechRateScale: Float { self == .sleep ? 0.92 : 1.0 }

    /// How far the pauses in the middle of a guided script may stretch in long sessions.
    /// Beyond this, the remaining time is left as silence (with sound) after the guidance,
    /// rather than leaving the listener in ever longer gaps between sentences.
    var maximumPauseStretch: Double {
        switch self {
        case .sleep: return 2.0
        case .deepRelaxation: return 2.5
        case .meditate: return 4.0
        case .stressRelief: return 2.5
        case .focus: return 3.0
        }
    }

    var defaultMusic: MusicStyle {
        switch self {
        case .meditate: return .bowls
        case .stressRelief: return .melodic
        default: return .ambient
        }
    }

    var defaultMusicLevel: Double { self == .sleep ? 0.55 : 0.65 }

    /// Root note (MIDI) for the generated music; each mode gets its own key.
    var musicRootMidi: Int32 {
        switch self {
        case .sleep: return 50           // D3
        case .deepRelaxation: return 53  // F3
        case .meditate: return 49        // C#3
        case .stressRelief: return 52    // E3
        case .focus: return 55           // G3
        }
    }

    // MARK: Beat and chant layers (see SCIENCE.md §14)

    /// Slow, low rhythms for winding down; the ~4/s shamanic drum for absorbed, open-eyed
    /// states; no singing for focus, since vocal sound competes with thinking.
    var defaultRhythm: RhythmStyle {
        switch self {
        case .sleep, .deepRelaxation: return .heartbeat
        case .meditate: return .shamanic
        case .stressRelief, .focus: return .tribal
        }
    }

    var defaultRhythmLevel: Double {
        switch self {
        case .sleep: return 0.35
        case .focus: return 0.3
        default: return 0.5
        }
    }

    var defaultChant: ChantStyle {
        switch self {
        case .sleep, .stressRelief: return .choir
        case .deepRelaxation, .meditate: return .throat
        case .focus: return .off
        }
    }

    var defaultChantLevel: Double { self == .sleep ? 0.35 : 0.5 }

    /// The shamanic drum is meant to absorb, not to put you to sleep.
    var rhythmStyles: [RhythmStyle] {
        self == .sleep ? RhythmStyle.allCases.filter { $0 != .shamanic } : RhythmStyle.allCases
    }

    /// Binaural beats start at alpha (10 Hz) and glide to the target over the first part of
    /// a session ("dynamic" beats, as in the 2024 sleep study) instead of starting there.
    static let glideStartHz: Double = 10

    /// How the beat moves once it arrives (see SCIENCE.md §14):
    /// `wave` is the slow up-and-down swing as a fraction of the target, `wavePeriod` its
    /// length in seconds, `drift` where the target has sunk to by the end (1 = no drift),
    /// and `returnsToAlpha` whether the last minutes rise back to 10 Hz to come out alert.
    var beatJourney: (wave: Double, wavePeriod: Double, drift: Double, returnsToAlpha: Bool) {
        switch self {
        case .sleep: return (0, 300, 0.8, false)            // keep sinking, never come back up
        case .deepRelaxation: return (0.15, 300, 0.9, true)
        case .meditate: return (0.2, 240, 1, true)          // drift between alpha-theta and deeper theta
        case .stressRelief: return (0.15, 240, 1, true)
        case .focus: return (0.1, 300, 1, false)            // stay in beta
        }
    }

    /// The trance drum is too activating for falling asleep.
    var musicStyles: [MusicStyle] {
        self == .sleep ? MusicStyle.allCases.filter { $0 != .trance } : MusicStyle.allCases
    }
}

enum NoiseColor: String, CaseIterable, Identifiable, Codable {
    case off, white, pink, brown
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "Off"
        case .white: return "White"
        case .pink: return "Pink"
        case .brown: return "Brown"
        }
    }
    var detail: String {
        switch self {
        case .off: return "No noise"
        case .white: return "Equal energy per frequency: bright, hiss-like"
        case .pink: return "Energy falls 3 dB per octave: like steady rain"
        case .brown: return "Energy falls 6 dB per octave: deep, like distant surf"
        }
    }
}

enum LightOption: String, CaseIterable, Identifiable, Codable {
    case off, screen, flashlight
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "Off"
        case .screen: return "Screen glow"
        case .flashlight: return "Flashlight"
        }
    }
}

enum LightPattern: String, CaseIterable, Identifiable, Codable {
    case steady, breathing
    var id: String { rawValue }
    var title: String {
        switch self {
        case .steady: return "Steady"
        case .breathing: return "Breathing wave"
        }
    }
}

struct BreathPattern: Codable, Hashable, Identifiable {
    var name: String
    var inhale: Double
    var holdIn: Double
    var exhale: Double
    var holdOut: Double

    var id: String { name }
    var cycle: Double { inhale + holdIn + exhale + holdOut }
    var breathsPerMinute: Double { 60 / cycle }

    var shortLabel: String {
        let phases: [Double] = [inhale, holdIn, exhale, holdOut]
        var parts: [String] = []
        for seconds in phases where seconds > 0 {
            if seconds.rounded() == seconds {
                parts.append(String(Int(seconds)))
            } else {
                parts.append(String(format: "%.1f", seconds))
            }
        }
        return parts.joined(separator: " · ")
    }

    static let relaxed = BreathPattern(name: "Relaxed", inhale: 4, holdIn: 0, exhale: 6, holdOut: 0)
    static let sleep = BreathPattern(name: "Sleep", inhale: 4, holdIn: 0, exhale: 8, holdOut: 0)
    static let resonance = BreathPattern(name: "Resonance", inhale: 5, holdIn: 0, exhale: 5, holdOut: 0)
    static let box = BreathPattern(name: "Box", inhale: 4, holdIn: 4, exhale: 4, holdOut: 4)
    static let all: [BreathPattern] = [.relaxed, .sleep, .resonance, .box]

    /// Level 0…1 (raised-cosine, never a step) and the matching instruction.
    func state(at time: TimeInterval) -> (level: Double, label: String) {
        guard cycle > 0 else { return (0.5, "") }
        let u = time.truncatingRemainder(dividingBy: cycle)
        if u < inhale {
            return (0.5 - 0.5 * cos(.pi * u / inhale), "Breathe in")
        }
        if u < inhale + holdIn {
            return (1, "Hold")
        }
        if u < inhale + holdIn + exhale {
            let x = (u - inhale - holdIn) / exhale
            return (0.5 + 0.5 * cos(.pi * x), "Breathe out")
        }
        return (0, "Rest")
    }
}

enum BeatBand {
    static func name(for hz: Double) -> String {
        switch hz {
        case ..<4: return "Delta range"
        case ..<8: return "Theta range"
        case ..<13: return "Alpha range"
        case ..<30: return "Beta range"
        default: return "Gamma range"
        }
    }

    /// One-tap settings, one per band.
    static let presets: [(name: String, hz: Double)] = [
        ("Delta 2", 2), ("Theta 6", 6), ("Alpha 10", 10), ("Beta 16", 16), ("Gamma 40", 40)
    ]

    /// What the research says for each band, briefly and honestly.
    static func note(for hz: Double) -> String {
        switch hz {
        case ..<4: return "Delta: deep sleep's rhythm. A 2024 study found slowly descending delta beats helped people fall asleep faster than a sham tone."
        case ..<8: return "Theta: drowsy, dreamy states. Small studies link it to relaxation; a 2019 trial for poor sleep found little effect."
        case ..<13: return "Alpha: calm and awake. The most common choice in studies of beats for anxiety, which show a small-to-moderate average effect."
        case ..<30: return "Beta: alert attention. Evidence for focus is mixed and small."
        default: return "Gamma (40 Hz): studied for attention and memory with mixed results. Not a treatment for anything."
        }
    }
}
