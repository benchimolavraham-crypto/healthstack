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
    /// Move the binaural beat through the session (glide in, slow waves, come back up)
    /// instead of holding one frequency.
    var beatJourney: Bool
    /// Set for one session when a free user spends a credit: any length, any voice.
    /// Never restored from disk.
    var premiumUnlocked: Bool?
    /// Minutes between interval bells for this session (the Timer sets it); nil uses the
    /// spacing chosen in Settings. Optional so older saved settings still load.
    var bellEveryMinutes: Int?
    /// True for a plain meditation timer started from Home.
    var isTimer: Bool?
    /// Focus only: work in rounds of focus and short breaks. Nil for a continuous session.
    var pomodoro: PomodoroPlan?
    /// Sleep only: the key of a bedtime story to read instead of the body scan
    /// (see `ScriptLibrary.stories`). Nil for the usual guidance.
    var story: String?
    /// Set when the session is one day of a multi-day program, so finishing it can be
    /// counted. Never restored from disk.
    var programDay: ProgramDayTag?

    static func defaults(for mode: SessionMode) -> SessionConfiguration {
        SessionConfiguration(
            mode: mode,
            guided: true,
            minutes: mode.defaultMinutes,
            binauralEnabled: true,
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
            beatJourney: true
        )
    }

    var duration: TimeInterval { Double(max(1, minutes)) * 60 }

    /// The fade never takes more than half the session.
    var fadeDuration: TimeInterval { min(max(0, fadeMinutes) * 60, duration * 0.5) }

    /// How long the binaural glide in takes: a third of the session, at most 10 minutes.
    var glideDuration: TimeInterval { min(600, duration / 3) }

    /// The binaural beat at time `t`. With the journey on: a smooth glide from 10 Hz down
    /// (or up) to the target, then slow waves around it (and, for Sleep, a slow drift lower),
    /// then for most modes a rise back to 10 Hz over the last minutes. Without it: steady.
    func beat(at t: TimeInterval) -> Double {
        guard beatJourney else { return beatHz }
        let journey = mode.beatJourney
        let start = SessionMode.glideStartHz
        let glide = glideDuration
        let comeBack = journey.returnsToAlpha ? min(300, duration * 0.12) : 0

        func ease(_ x: Double) -> Double { 0.5 - 0.5 * cos(.pi * min(1, max(0, x))) }

        if t < glide { return start + (beatHz - start) * ease(t / glide) }

        // The middle: drift and slow waves around the target.
        let core = max(1, duration - glide)
        let into = t - glide
        let target = beatHz * (1 - (1 - journey.drift) * min(1, into / core))
        let waveIn = min(1, into / 60)                      // let the wave start softly
        let wave = target * journey.wave * waveIn * sin(2 * .pi * into / journey.wavePeriod)
        var hz = target + wave

        // The end: rise back to alpha so you come out clear-headed.
        if comeBack > 0 && t > duration - comeBack {
            hz += (start - hz) * ease((t - (duration - comeBack)) / comeBack)
        }
        return min(40, max(1, hz))
    }

    // MARK: Persistence (last-used settings per mode)

    private static func key(for mode: SessionMode) -> String { "config.v3.\(mode.rawValue)" }

    /// Whether settings for this mode have been saved on this iPhone.
    static func hasSaved(for mode: SessionMode) -> Bool {
        UserDefaults.standard.data(forKey: key(for: mode)) != nil
    }

    static func load(for mode: SessionMode) -> SessionConfiguration {
        guard let data = UserDefaults.standard.data(forKey: key(for: mode)),
              var config = try? JSONDecoder().decode(SessionConfiguration.self, from: data)
        else { return defaults(for: mode) }
        // Never restore the flashlight automatically; it must be chosen deliberately each time.
        if config.light == .flashlight { config.light = .off }
        if !mode.musicStyles.contains(config.music) { config.music = mode.defaultMusic }
        if !mode.rhythmStyles.contains(config.rhythm) { config.rhythm = mode.defaultRhythm }
        config.premiumUnlocked = nil
        config.programDay = nil
        if let story = config.story, mode != .sleep || ScriptLibrary.story(key: story) == nil { config.story = nil }
        return config
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key(for: mode))
        }
    }
}
