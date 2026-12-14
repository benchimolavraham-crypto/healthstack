import Foundation

/// Pre-recorded natural voices bundled with the app.
///
/// The recordings are produced offline by tools/render_voice.py using Kokoro, an open-source
/// (Apache-2.0) neural text-to-speech model, and described in Resources/VoiceManifest.json.
/// If a line has no matching recording, the app falls back to the iPhone's built-in voice
/// for that line, so the app always works, recordings or not.
struct NaturalVoice: Identifiable, Decodable {
    struct Line: Decodable {
        let file: String
        let duration: Double
        let hash: String
    }

    let key: String
    let name: String
    let detail: String
    let lines: [String: Line]
    /// Premium voices need Stillwave Premium. Missing in the manifest = free.
    let premium: Bool?

    var id: String { key }
    var isPremium: Bool { premium ?? false }

    /// The recording for a script line, if present and recorded from the current text.
    func recording(for line: ScriptLine) -> (url: URL, duration: Double)? {
        guard let entry = lines[line.id], entry.hash == scriptTextHash(line.text),
              let url = Bundle.main.url(forResource: entry.file, withExtension: "m4a")
        else { return nil }
        return (url, entry.duration)
    }
}

enum VoiceCatalog {
    private struct Manifest: Decodable {
        let sampleRate: Double
        let voices: [NaturalVoice]
    }

    private static let manifest: Manifest? = {
        guard let url = Bundle.main.url(forResource: "VoiceManifest", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Manifest.self, from: data)
    }()

    /// Sample rate of every bundled recording (mono).
    static var sampleRate: Double { manifest?.sampleRate ?? 24_000 }

    static var voices: [NaturalVoice] { manifest?.voices ?? [] }

    static func voice(key: String) -> NaturalVoice? {
        voices.first { $0.key == key }
    }
}

/// Which guide voice the user chose. Stored in UserDefaults as a string.
enum GuideVoiceChoice: Equatable {
    case natural(String)
    case system

    init(storedValue: String?) {
        if let value = storedValue, value.hasPrefix("natural:") {
            self = .natural(String(value.dropFirst("natural:".count)))
        } else if storedValue == "system" {
            self = .system
        } else if let first = VoiceCatalog.voices.first {
            self = .natural(first.key)
        } else {
            self = .system
        }
    }

    var storedValue: String {
        switch self {
        case .natural(let key): return "natural:\(key)"
        case .system: return "system"
        }
    }

    var naturalVoice: NaturalVoice? {
        if case .natural(let key) = self { return VoiceCatalog.voice(key: key) }
        return nil
    }

    /// The voice to actually use: a premium voice falls back to the first free voice
    /// when Premium isn't active.
    func usableVoice(premiumActive: Bool) -> NaturalVoice? {
        guard let voice = naturalVoice else { return nil }
        if voice.isPremium && !premiumActive {
            return VoiceCatalog.voices.first { !$0.isPremium }
        }
        return voice
    }
}
