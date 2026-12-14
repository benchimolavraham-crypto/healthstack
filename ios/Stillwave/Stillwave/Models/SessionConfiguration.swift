import Foundation

struct SessionConfiguration: Codable, Equatable {
    var mode: SessionMode
    var guided: Bool
    var minutes: Int
    var binauralEnabled: Bool
    var beatHz: Double
    var carrierHz: Double
    var toneLevel: Double
    var noise: NoiseColor
    var noiseLevel: Double
    var light: LightOption
    var lightPattern: LightPattern
    var fadeMinutes: Double
    var intervalBells: Bool
    var breath: BreathPattern
    var music: MusicStyle
    var musicLevel: Double
    var rhythm: RhythmStyle
    var rhythmLevel: Double
    var chant: ChantStyle
    var chantLevel: Double
    /// Glide the binaural beat in from 10 Hz instead of starting at the target.
    var beatGlide: Bool
    /// Set for one session when a free user spends a credit: any length, any voice.
    /// Never restored from disk.
    var premiumUnlocked: Bool?

    static func defaults(for mode: SessionMode) -> SessionConfiguration {
        SessionConfiguration(
            mode: mode,
            guided: true,
            minutes: mode.defaultMinutes,
            binauralEnabled: mode != .meditate,
            beatHz: mode.defaultBeatHz,
            carrierHz: mode.defaultCarrierHz,
            toneLevel: 0.35,
            noise: mode.defaultNoise,
            noiseLevel: mode.defaultNoiseLevel,
            light: .off,
            lightPattern: .breathing,
            fadeMinutes: mode.defaultFadeMinutes,
            intervalBells: false,
            breath: mode.defaultBreath,
            music: mode.defaultMusic,
            musicLevel: mode.defaultMusicLevel,
            rhythm: mode.defaultRhythm,
            rhythmLevel: mode.defaultRhythmLevel,
            chant: mode.defaultChant,
            chantLevel: mode.defaultChantLevel,
            beatGlide: true
        )
    }

    var duration: TimeInterval { Double(max(1, minutes)) * 60 }

    /// The fade never takes more than half the session.
    var fadeDuration: TimeInterval { min(max(0, fadeMinutes) * 60, duration * 0.5) }

    /// How long the binaural glide takes: a third of the session, at most 10 minutes.
    var glideDuration: TimeInterval { min(600, duration / 3) }

    /// The binaural beat at time `t`: a smooth glide from 10 Hz to the target, then steady.
    func beat(at t: TimeInterval) -> Double {
        guard beatGlide, glideDuration > 0 else { return beatHz }
        let x = min(1, max(0, t / glideDuration))
        let eased = 0.5 - 0.5 * cos(.pi * x)
        return SessionMode.glideStartHz + (beatHz - SessionMode.glideStartHz) * eased
    }

    // MARK: Persistence (last-used settings per mode)

    private static func key(for mode: SessionMode) -> String { "config.v3.\(mode.rawValue)" }

    static func load(for mode: SessionMode) -> SessionConfiguration {
        guard let data = UserDefaults.standard.data(forKey: key(for: mode)),
              var config = try? JSONDecoder().decode(SessionConfiguration.self, from: data)
        else { return defaults(for: mode) }
        // Never restore the flashlight automatically; it must be chosen deliberately each time.
        if config.light == .flashlight { config.light = .off }
        if !mode.musicStyles.contains(config.music) { config.music = mode.defaultMusic }
        if !mode.rhythmStyles.contains(config.rhythm) { config.rhythm = mode.defaultRhythm }
        config.premiumUnlocked = nil
        return config
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key(for: mode))
        }
    }
}
