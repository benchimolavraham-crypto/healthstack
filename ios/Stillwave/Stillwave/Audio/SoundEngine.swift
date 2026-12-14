import AVFoundation

/// Owns the `AVAudioEngine` graph and the audio session.
///
///     SynthCore (tones, noise, bell) ──────────────────────────────┐
///     MusicCore (music) ──┐                                        │
///     LayersCore (beat, chant) ─┴→ music bus → hall reverb ────────┼─→ main mixer → limiter → output
///     recorded guide voice (AVAudioPlayerNode) ────────────────────┘
///
/// Tones, noise and music are generated on the device in real time; the only audio files
/// are the bundled voice recordings. Nothing uses the network.
@MainActor
final class SoundEngine {
    private let engine = AVAudioEngine()
    private var core: SynthCore?
    private var music: MusicCore?
    private var layers: LayersCore?
    private let musicBus = AVAudioMixerNode()
    private let reverb = AVAudioUnitReverb()
    private let voicePlayer = AVAudioPlayerNode()
    private var voiceFormat: AVAudioFormat?
    private var shouldRun = false
    private var generation = 0
    private var voiceGeneration = 0
    private var voicePlaying = false
    private var voicePaused = false
    private var configObserver: NSObjectProtocol?

    /// Activates a `.playback` session (keeps playing with the screen locked and
    /// the ring/silent switch on silent) and starts the engine.
    func start() throws {
        generation &+= 1
        shouldRun = true
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
        if core == nil { buildGraph() }
        if !engine.isRunning { try engine.start() }
        if voicePaused {
            voicePaused = false
            voicePlayer.play()
        }
    }

    private func buildGraph() {
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        let sampleRate = hardware.sampleRate > 0 ? hardware.sampleRate : 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }

        let core = SynthCore(sampleRate: sampleRate)
        let node = core.makeSourceNode(format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.core = core

        let music = MusicCore(sampleRate: sampleRate)
        let musicNode = music.makeSourceNode(format: format)
        reverb.loadFactoryPreset(.largeHall2)
        reverb.wetDryMix = 45
        let layers = LayersCore(sampleRate: sampleRate)
        let layersNode = layers.makeSourceNode(format: format)
        engine.attach(musicNode)
        engine.attach(layersNode)
        engine.attach(musicBus)
        engine.attach(reverb)
        engine.connect(musicNode, to: musicBus, format: format)
        engine.connect(layersNode, to: musicBus, format: format)
        engine.connect(musicBus, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: format)
        self.music = music
        self.layers = layers

        let voiceFormat = AVAudioFormat(standardFormatWithSampleRate: VoiceCatalog.sampleRate, channels: 1)
        engine.attach(voicePlayer)
        engine.connect(voicePlayer, to: engine.mainMixerNode, format: voiceFormat)
        self.voiceFormat = voiceFormat

        // Apple's peak limiter between the mix and the output, so the sum of voice, music,
        // tones and bells can never clip, whatever the slider positions.
        let limiterDescription = AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0)
        let limiter = AVAudioUnitEffect(audioComponentDescription: limiterDescription)
        engine.attach(limiter)
        engine.disconnectNodeOutput(engine.mainMixerNode)
        engine.connect(engine.mainMixerNode, to: limiter, format: format)
        engine.connect(limiter, to: engine.outputNode, format: format)

        engine.mainMixerNode.outputVolume = 1
        engine.prepare()

        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.restartAfterConfigurationChange() }
        }
    }

    private func restartAfterConfigurationChange() {
        guard shouldRun, !engine.isRunning else { return }
        try? engine.start()
        if voicePlaying && !voicePaused { voicePlayer.play() }
    }

    // MARK: Synth and music

    func set(_ param: SynthCore.Param, _ value: Double) {
        core?.setTarget(param, Float(value))
    }

    func ringBell() {
        core?.ringBell()
    }

    func setMusic(style: MusicStyle, rootMidi: Int32, calm: Bool) {
        music?.setStyle(style)
        music?.setKey(rootMidi: rootMidi, calm: calm)
    }

    func setMusicBreath(level: Double?, exhaleCount: Int) {
        if let level {
            music?.setBreath(level: Float(level), exhaleCount: Int32(truncatingIfNeeded: exhaleCount))
        } else {
            music?.clearBreath()
        }
    }

    func setMusicLevel(_ level: Double) {
        music?.setLevel(Float(level))
    }

    /// Beat and chant layers. Builds the chant voices for the key the first time it's used.
    func setLayers(rhythm: RhythmStyle, chant: ChantStyle, rootMidi: Int32,
                   rhythmLevel: Double, chantLevel: Double, heartbeatBPM: Double) {
        guard let layers else { return }
        if chant != .off { layers.prepare(rootMidi: rootMidi) }
        layers.setStyles(rhythm: rhythm, chant: chant)
        layers.setLevels(rhythm: Float(rhythmLevel), chant: Float(chantLevel))
        layers.setHeartbeat(bpm: Float(heartbeatBPM))
    }

    func setLayersBreath(level: Double?, exhaleCount: Int, exhaleSeconds: Double) {
        layers?.setBreath(level: level.map { Float($0) }, exhaleCount: Int32(truncatingIfNeeded: exhaleCount),
                          exhaleSeconds: Float(exhaleSeconds))
    }

    // MARK: Recorded voice

    var isVoicePlaying: Bool { voicePlaying }

    /// Plays a bundled recording. Returns false if it cannot be played, so the caller can
    /// fall back to text-to-speech. `completion` runs on the main actor when the line has
    /// finished (not when it was stopped or replaced).
    @discardableResult
    func playVoice(url: URL, volume: Float, completion: @escaping @MainActor () -> Void) -> Bool {
        guard engine.isRunning, let file = try? AVAudioFile(forReading: url) else { return false }
        if voiceFormat != file.processingFormat {
            voicePlayer.stop()
            engine.disconnectNodeOutput(voicePlayer)
            engine.connect(voicePlayer, to: engine.mainMixerNode, format: file.processingFormat)
            voiceFormat = file.processingFormat
        }
        voiceGeneration &+= 1
        let gen = voiceGeneration
        voicePlayer.stop()
        voicePlayer.volume = max(0, min(1, volume))
        voicePlayer.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.voiceGeneration == gen else { return }
                    self.voicePlaying = false
                    completion()
                }
            }
        }
        voicePlaying = true
        voicePaused = false
        voicePlayer.play()
        return true
    }

    func pauseVoice() {
        guard voicePlaying else { return }
        voicePaused = true
        voicePlayer.pause()
    }

    func stopVoice() {
        voiceGeneration &+= 1
        voicePlaying = false
        voicePaused = false
        voicePlayer.stop()
    }

    // MARK: Lifecycle

    /// Pauses the engine once the gain ramp has had time to reach silence.
    func pause(after delay: TimeInterval) {
        pauseVoice()
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == gen else { return }
                self.engine.pause()
            }
        }
    }

    /// Stops the engine and releases the audio session after `delay`, unless a new
    /// session has started in the meantime.
    func stop(after delay: TimeInterval) {
        shouldRun = false
        stopVoice()
        music?.setLevel(0)
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == gen else { return }
                self.engine.stop()
                self.music?.setStyle(.off)
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}
