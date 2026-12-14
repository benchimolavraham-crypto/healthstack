import Foundation

/// The one-time health & safety check: age, contraindications for light features, and
/// agreement to the Terms. Answers stay on the device. Any "yes" to a light question
/// locks every light feature (screen glow and flashlight) until the screening is retaken.
enum SafetyScreening {
    /// Bump together with the Terms version to make everyone accept again.
    static let currentVersion = 1
    static let termsVersion = 1

    struct Question: Identifiable {
        let id: String
        let text: String
        /// A "yes" turns the light features off.
        let restrictsLight: Bool
    }

    static let questions: [Question] = [
        Question(id: "epilepsy",
                 text: "Have you, or a parent, child, brother or sister, ever had epilepsy or a seizure of any kind?",
                 restrictsLight: true),
        Question(id: "photosensitive",
                 text: "Have flashing lights, patterns, screens or video games ever given you a seizure, fainting, loss of awareness, a migraine or a severe headache?",
                 restrictsLight: true),
        Question(id: "brain",
                 text: "In the past 12 months, have you had a head injury, concussion or brain surgery?",
                 restrictsLight: true),
        Question(id: "pregnant",
                 text: "Are you pregnant?",
                 restrictsLight: true),
        Question(id: "threshold",
                 text: "Are you withdrawing from alcohol, sedatives or other drugs, severely sleep-deprived, or taking medication that lowers your seizure threshold or makes you sensitive to light?",
                 restrictsLight: true),
        Question(id: "mentalHealth",
                 text: "Do you have, or have you had, psychosis, bipolar disorder, a dissociative disorder, PTSD, severe depression or thoughts of suicide?",
                 restrictsLight: false),
    ]

    private enum Keys {
        static let version = "safetyVersion"
        static let date = "safetyAcceptedAt"
        static let termsVersion = "safetyTermsVersion"
        static let lightRestricted = "safetyLightRestricted"
        static let answers = "safetyAnswers"
    }

    static var versionKey: String { Keys.version }
    static var lightRestrictedKey: String { Keys.lightRestricted }

    static var isComplete: Bool {
        UserDefaults.standard.integer(forKey: Keys.version) >= currentVersion
    }

    static var lightRestricted: Bool {
        UserDefaults.standard.bool(forKey: Keys.lightRestricted)
    }

    static var acceptedAt: Date? {
        let t = UserDefaults.standard.double(forKey: Keys.date)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    static func restrictsLight(_ answers: [String: Bool]) -> Bool {
        questions.contains { $0.restrictsLight && answers[$0.id] == true }
    }

    /// Records the completed screening and the acceptance of the current Terms.
    static func record(answers: [String: Bool]) {
        let defaults = UserDefaults.standard
        defaults.set(restrictsLight(answers), forKey: Keys.lightRestricted)
        defaults.set(answers, forKey: Keys.answers)
        defaults.set(Date().timeIntervalSince1970, forKey: Keys.date)
        defaults.set(termsVersion, forKey: Keys.termsVersion)
        defaults.set(currentVersion, forKey: Keys.version)
    }
}
