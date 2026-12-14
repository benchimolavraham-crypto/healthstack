import AVFoundation

/// Owns the `AVAudioEngine` graph and the audio session. All sound is generated
/// on-device by `SynthCore`; there are no audio files and no network access.
@MainActor
final class SoundEngine {
    private let engine = AVAudioEngine()
    private var core: SynthCore?
    private var shouldRun = false
    private var generation = 0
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
    }

    private func buildGraph() {
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        let sampleRate = hardware.sampleRate > 0 ? hardware.sampleRate : 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        let core = SynthCore(sampleRate: sampleRate)
        let node = core.makeSourceNode(format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1
        engine.prepare()
        self.core = core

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
    }

    func set(_ param: SynthCore.Param, _ value: Double) {
        core?.setTarget(param, Float(value))
    }

    func ringBell() {
        core?.ringBell()
    }

    /// Pauses the engine once the gain ramp has had time to reach silence.
    func pause(after delay: TimeInterval) {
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
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == gen else { return }
                self.engine.stop()
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}
