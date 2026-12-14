import Foundation

// The short "what are you here for?" quiz shown after the health & safety check.
// It only picks a practice and its starting settings. Answers stay on this iPhone.

enum QuizGoal: String, CaseIterable, Identifiable {
    case sleep, stress, focus, meditate, relax

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sleep: return "Sleep better"
        case .stress: return "Calm stress"
        case .focus: return "Focus"
        case .meditate: return "Meditate deeper"
        case .relax: return "Relax"
        }
    }

    var symbol: String {
        switch self {
        case .sleep: return "moon.stars"
        case .stress: return "wind"
        case .focus: return "scope"
        case .meditate: return "leaf"
        case .relax: return "water.waves"
        }
    }

    var mode: SessionMode {
        switch self {
        case .sleep: return .sleep
        case .stress: return .stressRelief
        case .focus: return .focus
        case .meditate: return .meditate
        case .relax: return .deepRelaxation
        }
    }
}

enum QuizTime: String, CaseIterable, Identifiable {
    case bedtime, daytime, work

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bedtime: return "At bedtime"
        case .daytime: return "During the day"
        case .work: return "At work or study"
        }
    }

    var symbol: String {
        switch self {
        case .bedtime: return "bed.double"
        case .daytime: return "sun.max"
        case .work: return "briefcase"
        }
    }
}

enum QuizExperience: String, CaseIterable, Identifiable {
    case new, occasional, regular

    var id: String { rawValue }

    var title: String {
        switch self {
        case .new: return "I'm new to this"
        case .occasional: return "I've tried it a few times"
        case .regular: return "I practise regularly"
        }
    }

    var symbol: String {
        switch self {
        case .new: return "sparkle"
        case .occasional: return "circle.lefthalf.filled"
        case .regular: return "circle.fill"
        }
    }
}

enum QuizVoice: String, CaseIterable, Identifiable {
    case guided, unguided, noPreference

    var id: String { rawValue }

    var title: String {
        switch self {
        case .guided: return "Guide voice"
        case .unguided: return "Just sound"
        case .noPreference: return "Either"
        }
    }
}

enum QuizSound: String, CaseIterable, Identifiable {
    case rhythm, soft, noPreference

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rhythm: return "Rhythm & drums"
        case .soft: return "Soft & gentle"
        case .noPreference: return "Either"
        }
    }
}

struct QuizAnswers: Equatable {
    var goal: QuizGoal?
    var time: QuizTime?
    var experience: QuizExperience?
    var voice: QuizVoice = .noPreference
    var sound: QuizSound = .noPreference

    var isComplete: Bool { goal != nil && time != nil && experience != nil }
}

struct QuizRecommendation {
    let mode: SessionMode
    let configuration: SessionConfiguration
    /// One plain sentence on why this was suggested.
    let reason: String
}

@MainActor
enum PersonalQuiz {
    private static let answersKey = "quizAnswers"
    private static func seedKey(for mode: SessionMode) -> String { "quizSeed.\(mode.rawValue)" }

    // MARK: Recommendation

    static func recommend(_ answers: QuizAnswers) -> QuizRecommendation {
        let goal: QuizGoal = answers.goal ?? .relax
        let time: QuizTime = answers.time ?? .daytime
        let experience: QuizExperience = answers.experience ?? .occasional
        let mode: SessionMode = goal.mode

        var config = SessionConfiguration.defaults(for: mode)
        config.minutes = minutes(for: mode, time: time, experience: experience)
        config.breath = breath(for: goal, time: time, experience: experience)

        switch answers.voice {
        case .guided: config.guided = true
        case .unguided: config.guided = false
        case .noPreference: config.guided = true
        }

        switch answers.sound {
        case .rhythm:
            // Keep the mode's beat; for meditation, the absorbing shamanic drum.
            if config.rhythm == .off { config.rhythm = mode.defaultRhythm }
            if mode == .meditate { config.rhythm = .shamanic }
        case .soft:
            config.rhythm = .off
            config.chant = mode == .focus ? .off : .choir
            config.chantLevel = min(config.chantLevel, 0.35)
            if config.music == .trance { config.music = .ambient }
        case .noPreference:
            break
        }

        // Winding down at night: a lower beat and a longer fade for the waking modes.
        if time == .bedtime && mode != .sleep && mode != .focus {
            config.beatHz = min(config.beatHz, 6)
            config.fadeMinutes = min(mode.maxFadeMinutes, max(config.fadeMinutes, 3))
            if config.rhythm == .shamanic || config.rhythm == .tribal { config.rhythm = .heartbeat }
        }

        return QuizRecommendation(mode: mode, configuration: config,
                                  reason: reason(goal: goal, time: time, experience: experience,
                                                 mode: mode, minutes: config.minutes))
    }

    /// Picks from the mode's own length options, within the free length.
    private static func minutes(for mode: SessionMode, time: QuizTime, experience: QuizExperience) -> Int {
        var options: [Int] = mode.durationOptions.filter { $0 <= Rewards.freeMinuteLimit }
        if options.isEmpty { options = [mode.defaultMinutes] }
        var index: Int = options.firstIndex(of: mode.defaultMinutes) ?? (options.count - 1)
        switch experience {
        case .new: index -= 1
        case .occasional: break
        case .regular: index += 1
        }
        index = min(options.count - 1, max(0, index))
        var result: Int = options[index]
        if time == .work && mode != .focus { result = min(result, 15) }
        return result
    }

    private static func breath(for goal: QuizGoal, time: QuizTime, experience: QuizExperience) -> BreathPattern {
        switch goal {
        case .sleep:
            return .sleep
        case .stress:
            if time == .bedtime { return .sleep }
            if time == .work && experience != .new { return .box }
            return .relaxed
        case .focus:
            return .resonance
        case .meditate:
            if time == .bedtime { return .sleep }
            return experience == .new ? .relaxed : .resonance
        case .relax:
            return time == .bedtime ? .sleep : .relaxed
        }
    }

    private static func reason(goal: QuizGoal, time: QuizTime, experience: QuizExperience,
                               mode: SessionMode, minutes: Int) -> String {
        let why: String
        switch goal {
        case .sleep: why = "Sleep moves from a gentle body scan into silence with a long, slow out-breath"
        case .stress: why = "Stress Relief leans on long exhales and grounding to help you settle"
        case .focus: why = "Focus gives you a steady sound bed with only a few quiet check-ins"
        case .meditate: why = "Meditate centres on the breath and leaves room to go deeper"
        case .relax: why = "Deep Relaxation walks you through letting go of each part of the body"
        }
        let fit: String
        if time == .work {
            fit = "\(minutes) minutes fits into a break"
        } else if time == .bedtime && mode != .sleep && mode != .focus {
            fit = "a longer fade at the end lets you drift off"
        } else {
            switch experience {
            case .new: fit = "a shorter \(minutes)-minute session keeps it easy while you're new"
            case .occasional: fit = "\(minutes) minutes is a comfortable length to build on"
            case .regular: fit = "\(minutes) minutes gives you room to settle in"
            }
        }
        return "\(why), and \(fit)."
    }

    // MARK: Saved state (UserDefaults only)

    static var recommendedMode: SessionMode? {
        guard let raw = UserDefaults.standard.string(forKey: Prefs.recommendedMode) else { return nil }
        return SessionMode(rawValue: raw)
    }

    /// True when the person has their own saved settings for this mode, other than the ones
    /// an earlier quiz put there and they haven't changed since.
    static func hasOwnSettings(for mode: SessionMode) -> Bool {
        guard SessionConfiguration.hasSaved(for: mode) else { return false }
        guard let data = UserDefaults.standard.data(forKey: seedKey(for: mode)),
              let seed = try? JSONDecoder().decode(SessionConfiguration.self, from: data)
        else { return true }
        return SessionConfiguration.load(for: mode) != seed
    }

    /// Saves the recommendation. The suggested settings become the mode's starting settings
    /// only if the person hasn't saved their own (or asked to replace them).
    static func apply(_ recommendation: QuizRecommendation, answers: QuizAnswers, replaceOwnSettings: Bool) {
        let defaults = UserDefaults.standard
        let mode = recommendation.mode
        if replaceOwnSettings || !hasOwnSettings(for: mode) {
            var config = recommendation.configuration
            config.premiumUnlocked = nil
            config.save()
            if let data = try? JSONEncoder().encode(config) {
                defaults.set(data, forKey: seedKey(for: mode))
            }
        }
        defaults.set(recommendation.reason, forKey: Prefs.recommendationReason)
        defaults.set(mode.rawValue, forKey: Prefs.recommendedMode)
        saveAnswers(answers)
    }

    static func saveAnswers(_ answers: QuizAnswers) {
        var stored: [String: String] = [
            "voice": answers.voice.rawValue,
            "sound": answers.sound.rawValue,
        ]
        if let goal = answers.goal { stored["goal"] = goal.rawValue }
        if let time = answers.time { stored["time"] = time.rawValue }
        if let experience = answers.experience { stored["experience"] = experience.rawValue }
        UserDefaults.standard.set(stored, forKey: answersKey)
    }

    static func savedAnswers() -> QuizAnswers {
        var answers = QuizAnswers()
        guard let stored = UserDefaults.standard.dictionary(forKey: answersKey) as? [String: String] else {
            return answers
        }
        answers.goal = stored["goal"].flatMap { QuizGoal(rawValue: $0) }
        answers.time = stored["time"].flatMap { QuizTime(rawValue: $0) }
        answers.experience = stored["experience"].flatMap { QuizExperience(rawValue: $0) }
        answers.voice = stored["voice"].flatMap { QuizVoice(rawValue: $0) } ?? .noPreference
        answers.sound = stored["sound"].flatMap { QuizSound(rawValue: $0) } ?? .noPreference
        return answers
    }
}
