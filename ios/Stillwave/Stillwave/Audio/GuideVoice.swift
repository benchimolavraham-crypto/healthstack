import AVFoundation

/// On-device text-to-speech for the guided scripts (`AVSpeechSynthesizer`).
/// No recordings, no cloud voices: the best installed English voice is used.
/// Used only from the main thread; delegate callbacks are hopped to the main queue.
final class GuideVoice: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    private var busyFlag = false
    private var requestedAt: TimeInterval = 0
    private var cachedVoice: AVSpeechSynthesisVoice?
    private var cachedIdentifier: String?

    var voiceIdentifier: String? {
        didSet { if voiceIdentifier != oldValue { cachedVoice = nil } }
    }
    var rateMultiplier: Float = 0.85
    var onSpeakingChanged: ((Bool) -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
        synthesizer.usesApplicationAudioSession = true
    }

    /// True while an utterance is queued or being spoken.
    var isBusy: Bool {
        if synthesizer.isSpeaking { return true }
        if busyFlag && ProcessInfo.processInfo.systemUptime - requestedAt > 3 {
            busyFlag = false
        }
        return busyFlag
    }

    func speak(_ text: String, volume: Float, rateScale: Float = 1) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice()
        let rate = AVSpeechUtteranceDefaultSpeechRate * rateMultiplier * rateScale
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        utterance.pitchMultiplier = 0.96
        utterance.volume = min(max(volume, 0), 1)
        utterance.preUtteranceDelay = 0.15
        utterance.postUtteranceDelay = 0.3
        busyFlag = true
        requestedAt = ProcessInfo.processInfo.systemUptime
        synthesizer.speak(utterance)
    }

    func pause() {
        if synthesizer.isSpeaking { synthesizer.pauseSpeaking(at: .word) }
    }

    func resume() {
        if synthesizer.isPaused { synthesizer.continueSpeaking() }
    }

    func stop() {
        busyFlag = false
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func voice() -> AVSpeechSynthesisVoice? {
        if let cachedVoice, cachedIdentifier == voiceIdentifier { return cachedVoice }
        let resolved = Self.resolveVoice(identifier: voiceIdentifier)
        cachedVoice = resolved
        cachedIdentifier = voiceIdentifier
        return resolved
    }

    // MARK: Delegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        notify(true)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        notify(false)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        notify(false)
    }

    private func notify(_ speaking: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !speaking { self.busyFlag = self.synthesizer.isSpeaking }
            self.onSpeakingChanged?(speaking)
        }
    }

    // MARK: Voices

    /// Installed English voices, best quality first. Novelty voices are excluded.
    static func englishVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { lhs, rhs in
                if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
                if lhs.language != rhs.language { return lhs.language < rhs.language }
                return lhs.name < rhs.name
            }
    }

    static func resolveVoice(identifier: String?) -> AVSpeechSynthesisVoice? {
        if let identifier, !identifier.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            return voice
        }
        let voices = englishVoices()
        let preferred = Locale.preferredLanguages.first ?? "en-US"
        if preferred.hasPrefix("en"), let match = voices.first(where: { $0.language == preferred }) {
            return match
        }
        return voices.first(where: { $0.language == "en-US" })
            ?? voices.first
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }
}

extension AVSpeechSynthesisVoiceQuality {
    var label: String {
        switch self {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        case .default: return "Standard"
        @unknown default: return "Standard"
        }
    }
}
