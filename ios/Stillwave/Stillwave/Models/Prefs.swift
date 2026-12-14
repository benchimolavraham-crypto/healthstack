import Foundation

/// UserDefaults keys. Views use them with `@AppStorage`; the session reads them at start.
enum Prefs {
    static let onboardingComplete = "onboardingComplete"
    static let photosensitivityAckVersion = "photosensitivityAckVersion"
    static let voiceIdentifier = "voiceIdentifier"
    /// "natural:<key>" for a bundled recorded voice, or "system" for the iPhone's own voice.
    static let guideVoice = "guideVoice"
    static let speechRate = "speechRate"
    static let showCaptions = "showCaptions"
    static let shakeToStop = "shakeToStop"
    static let torchMaxLevel = "torchMaxLevel"
    static let torchAutoOffMinutes = "torchAutoOffMinutes"
    static let bellIntervalMinutes = "bellIntervalMinutes"
    static let masterVolume = "masterVolume"
    /// The personal quiz after the safety check (answers and seeds live in `PersonalQuiz`).
    static let quizComplete = "quizComplete"
    static let recommendedMode = "recommendedMode"
    static let recommendationReason = "recommendationReason"
    /// The paywall is offered once after the first quiz, then never pushed again.
    static let quizPaywallShown = "quizPaywallShown"

    /// Bump this to require users to re-read the photosensitivity warning.
    static let currentPhotosensitivityAckVersion = 1

    static let defaultSpeechRate = 0.85
    static let defaultTorchMaxLevel = 0.2
    static let defaultTorchAutoOffMinutes = 15.0
    static let defaultBellIntervalMinutes = 5.0
    static let defaultMasterVolume = 0.8

    static func double(_ key: String, default value: Double) -> Double {
        (UserDefaults.standard.object(forKey: key) as? NSNumber)?.doubleValue ?? value
    }

    static var hasAcknowledgedPhotosensitivity: Bool {
        UserDefaults.standard.integer(forKey: photosensitivityAckVersion) >= currentPhotosensitivityAckVersion
    }
}
