import AVFoundation
import Foundation
import MediaPlayer
import Observation
import SwiftUI
import UIKit

enum SessionPhase: Equatable {
    case idle, running, paused, completed, stopped
}

enum TorchStatus: Equatable {
    case notUsed
    case active
    case paused(String)
    case off(String)

    var message: String? {
        switch self {
        case .notUsed, .active: return nil
        case .paused(let text), .off(let text): return text
        }
    }
}

/// Orchestrates a session: clock, audio, guidance, light, fades and every safety cut-off.
/// A single 10 Hz main-thread timer drives everything, and it keeps running while the
/// screen is locked because the app holds an active `.playback` audio session.
@MainActor
@Observable
final class SessionController {
    // MARK: Observable state

    private(set) var phase: SessionPhase = .idle
    var config: SessionConfiguration = .defaults(for: .meditate)
    var masterVolume: Double = Prefs.double(Prefs.masterVolume, default: Prefs.defaultMasterVolume)
    private(set) var elapsedSeconds: Int = 0
    private(set) var caption: String?
    private(set) var torchStatus: TorchStatus = .notUsed
    private(set) var screenGlowEnabled = false
    private(set) var headphonesConnected = false
    private(set) var notice: String?
    private(set) var finalSeconds: TimeInterval = 0
    /// The history entry saved for the session that just ended (nil if it was too short).
    private(set) var lastRecordID: UUID?

    var isPresentingPlayer: Bool { phase != .idle }
    var isActive: Bool { phase == .running || phase == .paused }
    var lightsAvailable: Bool { config.light != .off && (screenGlowEnabled || torchStatus == .active) }

    // MARK: Collaborators

    private let engine = SoundEngine()
    private let voice = GuideVoice()
    private let torch = TorchController()
    /// Lock Screen / Dynamic Island countdown (see SessionLiveActivity.swift).
    private let liveActivity = SessionActivityController()
    private let safety: SafetyMonitor
    private let history: SessionHistory
    /// "Wake me gently": the sunrise and backup alarm after Sleep (see GentleWake.swift).
    let gentleWake: GentleWakeRunner

    // MARK: Internal state

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var clockBase: TimeInterval = 0
    @ObservationIgnored private var segmentStart: TimeInterval?
    @ObservationIgnored private var lastTick: TimeInterval = 0
    @ObservationIgnored private var cues: [ScheduledCue] = []
    @ObservationIgnored private var closingStart: TimeInterval = .infinity
    @ObservationIgnored private var lastSpeechEnd: TimeInterval = -100
    @ObservationIgnored private var voiceSpeaking = false
    @ObservationIgnored private var nextBellAt: TimeInterval = .infinity
    @ObservationIgnored private var torchLevel: Double = 0
    @ObservationIgnored private var torchOnSeconds: TimeInterval = 0
    @ObservationIgnored private var torchCap: Double = Prefs.defaultTorchMaxLevel
    @ObservationIgnored private var torchAutoOffSeconds: TimeInterval = Prefs.defaultTorchAutoOffMinutes * 60
    @ObservationIgnored private var bellInterval: TimeInterval = Prefs.defaultBellIntervalMinutes * 60
    @ObservationIgnored private var speechRate: Double = Prefs.defaultSpeechRate
    @ObservationIgnored private var naturalVoice: NaturalVoice?
    @ObservationIgnored private var exhaleCount = 0
    @ObservationIgnored private var wasExhaling = false
    @ObservationIgnored private var appIsActive = true
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored private var lastNowPlayingUpdate: TimeInterval = -100
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var remoteCommandsInstalled = false
    /// Pomodoro (Focus): the stage last heard (a bell rings when it changes) and how loud
    /// the sound bed is (1 while focusing, near silence during breaks, eased between).
    @ObservationIgnored private var pomodoroStageIndex = 0
    @ObservationIgnored private var pomodoroBed: Double = 1

    private static let fadeInSeconds: TimeInterval = 8
    private static let resumeRampSeconds: TimeInterval = 2

    init(safety: SafetyMonitor, history: SessionHistory) {
        self.safety = safety
        self.history = history
        self.gentleWake = GentleWakeRunner()
        gentleWake.attach(engine: engine)
        voice.onSpeakingChanged = { [weak self] speaking in
            MainActor.assumeIsolated { self?.speakingChanged(speaking) }
        }
        installObservers()
        updateHeadphones()
    }

    // MARK: Clock

    private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Precise elapsed time, for smooth animation (read inside a TimelineView).
    func displayElapsed() -> TimeInterval {
        if let segmentStart { return clockBase + (uptime - segmentStart) }
        return clockBase
    }

    var remainingSeconds: Int { max(0, Int(config.duration) - elapsedSeconds) }

    /// 1 → 0 over the fade-out window (ease-in-out), used for light.
    func lightFade(at t: TimeInterval) -> Double {
        let fade = config.fadeDuration
        guard fade > 0 else { return t >= config.duration ? 0 : 1 }
        let u = (t - (config.duration - fade)) / fade
        return 1 - LightSafety.smoothstep(u)
    }

    /// 1 → 0 over the fade-out window, squared so loudness falls away gently.
    private func audioFade(at t: TimeInterval) -> Double {
        let fade = config.fadeDuration
        guard fade > 0 else { return t >= config.duration ? 0 : 1 }
        let u = min(max((t - (config.duration - fade)) / fade, 0), 1)
        return (1 - u) * (1 - u)
    }

    // MARK: Lifecycle

    func start(_ newConfig: SessionConfiguration) {
        guard !isActive else { return }
        var configuration = newConfig
        // Health screening said light isn't safe for this person: no light of any kind.
        if SafetyScreening.lightRestricted || !SafetyScreening.isComplete { configuration.light = .off }
        if configuration.light == .flashlight && (!TorchController.isSupported || !Prefs.hasAcknowledgedPhotosensitivity) {
            configuration.light = .screen
        }
        // Pomodoro is Focus-only; it sets the length and runs without voice guidance.
        if configuration.mode != .focus { configuration.pomodoro = nil }
        if let plan = configuration.pomodoro {
            configuration.minutes = plan.totalMinutes
            configuration.guided = false
        }
        pomodoroStageIndex = 0
        pomodoroBed = 1
        config = configuration
        loadPreferences()
        gentleWake.sessionWillStart(mode: configuration.mode)

        clockBase = 0
        segmentStart = uptime
        lastTick = uptime
        elapsedSeconds = 0
        finalSeconds = 0
        caption = nil
        notice = nil
        lastSpeechEnd = -100
        voiceSpeaking = false
        torchLevel = 0
        torchOnSeconds = 0
        appIsActive = UIApplication.shared.applicationState != .background
        resumeAfterInterruption = false

        let recordedVoice = naturalVoice
        let rate = speechRate * Double(configuration.mode.speechRateScale)
        let plan = CuePlanner.plan(for: configuration) { line in
            recordedVoice?.recording(for: line)?.duration
                ?? CuePlanner.estimatedSpeechSeconds(line.text, rateMultiplier: rate)
        }
        cues = configuration.guided ? plan.cues : []
        closingStart = configuration.guided ? plan.closingStart : .infinity
        nextBellAt = configuration.mode.endsWithBell ? 1.5 : firstIntervalBell()

        screenGlowEnabled = configuration.light != .off
        torchStatus = configuration.light == .flashlight ? .active : .notUsed

        do {
            try engine.start()
        } catch {
            notice = "Audio could not start. Check that another app isn't using audio exclusively."
        }
        engine.set(.bell, 0.6)
        engine.setMusicLevel(0)
        applyMix(gainRamp: 0, at: 0)

        UIApplication.shared.isIdleTimerDisabled = configuration.light != .off
        updateHeadphones()
        installRemoteCommands()
        phase = .running
        startTimer()
        tick()
        liveActivity.sync(with: self)
    }

    func pause() {
        guard phase == .running else { return }
        clockBase = displayElapsed()
        segmentStart = nil
        stopTimer()
        phase = .paused
        torch.turnOff()
        torchLevel = 0
        if torchStatus == .active { torchStatus = .paused("Paused") }
        voice.pause()
        engine.set(.master, 0)
        engine.pause(after: 0.4)
        UIApplication.shared.isIdleTimerDisabled = false
        updateNowPlaying(force: true)
        liveActivity.sync(with: self)
    }

    func resume() {
        guard phase == .paused else { return }
        do {
            try engine.start()
        } catch {
            notice = "Audio could not resume."
        }
        segmentStart = uptime
        lastTick = uptime
        phase = .running
        notice = nil
        voice.resume()
        UIApplication.shared.isIdleTimerDisabled = config.light != .off && lightsAvailable
        startTimer()
        tick()
        updateNowPlaying(force: true)
        liveActivity.sync(with: self)
    }

    func togglePause() {
        if phase == .running { pause() } else if phase == .paused { resume() }
    }

    /// Immediate stop: light off first, then silence (≈0.3 s ramp to avoid a click).
    func stop() {
        guard isActive else { return }
        torch.turnOff()
        torchLevel = 0
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        finish(as: .stopped)
    }

    /// Turns every light effect off for the rest of this session; audio continues.
    func turnLightsOff() {
        torch.turnOff()
        torchLevel = 0
        if config.light == .flashlight { torchStatus = .off("Light turned off") }
        screenGlowEnabled = false
        config.light = .off
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Returns to the home screen after the summary.
    func dismiss() {
        if isActive { stop() }
        phase = .idle
        caption = nil
        notice = nil
        torchStatus = .notUsed
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        gentleWake.endNight()
    }

    private func finish(as outcome: SessionPhase) {
        let t = min(displayElapsed(), config.duration)
        stopTimer()
        clockBase = t
        segmentStart = nil
        elapsedSeconds = Int(t)
        finalSeconds = t

        torch.turnOff()
        torchLevel = 0
        if config.light == .flashlight, torchStatus == .active { torchStatus = .off("Session ended") }
        voice.stop()
        engine.stopVoice()
        voiceSpeaking = false
        caption = nil
        cues = []

        engine.set(.master, 0)
        if outcome == .completed && config.mode.endsWithBell {
            engine.set(.bell, 0.6)
            engine.ringBell()
            engine.stop(after: 9)
        } else {
            engine.set(.bell, 0)
            engine.stop(after: 0.35)
        }

        UIApplication.shared.isIdleTimerDisabled = false
        UserDefaults.standard.set(masterVolume, forKey: Prefs.masterVolume)

        lastRecordID = nil
        if t >= 30 {
            let entry = SessionRecord(date: Date(), mode: config.mode, plannedMinutes: config.minutes,
                                      seconds: t, completed: outcome == .completed)
            history.record(entry)
            lastRecordID = entry.id
            WidgetBridge.publish(history)
        }
        liveActivity.end()
        if outcome == .completed, let programDay = config.programDay {
            ProgramProgress.shared.markCompleted(programDay)
        }
        phase = outcome
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        // After a completed Sleep session the wake-up may keep a soft sound going.
        gentleWake.sessionDidFinish(completed: outcome == .completed)
    }

    // MARK: Timer

    private func startTimer() {
        stopTimer()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard phase == .running else { return }
        let now = uptime
        let dt = min(max(now - lastTick, 0), 0.5)
        lastTick = now
        let t = displayElapsed()

        if Int(t) != elapsedSeconds { elapsedSeconds = Int(t) }
        if t >= config.duration {
            finish(as: .completed)
            return
        }

        let fadeIn = min(1, t / Self.fadeInSeconds)
        let resumeRamp = segmentStart.map { min(1, (now - $0) / Self.resumeRampSeconds) } ?? 1
        let bed = updatePomodoro(at: t, dt: dt)
        applyMix(gainRamp: min(fadeIn, resumeRamp) * audioFade(at: t) * bed, at: t)

        updateBreathSync(at: t)
        processCues(at: t)
        processBells(at: t)
        updateTorch(at: t, dt: dt)
        updateNowPlaying(force: false)
    }

    private func applyMix(gainRamp: Double, at t: TimeInterval) {
        engine.set(.master, masterVolume * gainRamp)
        engine.set(.tone, config.binauralEnabled ? config.toneLevel : 0)
        engine.set(.carrier, config.carrierHz)
        engine.set(.beat, config.beat(at: t))
        engine.set(.white, config.noise == .white ? config.noiseLevel : 0)
        engine.set(.pink, config.noise == .pink ? config.noiseLevel : 0)
        engine.set(.brown, config.noise == .brown ? config.noiseLevel : 0)
        engine.set(.duck, voiceSpeaking ? 0.6 : 1)
        engine.setMusic(style: config.music, rootMidi: config.mode.musicRootMidi, calm: config.mode == .sleep)
        let musicDuck = voiceSpeaking ? 0.7 : 1
        engine.setMusicLevel(config.music == .off ? 0 : config.musicLevel * masterVolume * gainRamp * musicDuck)

        // Beat and chant. The heartbeat slows from 62 to 52 bpm across the session;
        // the chant steps well back while the guide speaks (wordless, but still a voice).
        let progress = min(1, t / max(1, config.duration))
        engine.setLayers(rhythm: config.rhythm, chant: config.chant, rootMidi: config.mode.musicRootMidi,
                         rhythmLevel: config.rhythmLevel * masterVolume * gainRamp * (voiceSpeaking ? 0.8 : 1),
                         chantLevel: config.chantLevel * masterVolume * gainRamp * (voiceSpeaking ? 0.45 : 1),
                         heartbeatBPM: 62 - 10 * progress)
    }

    // MARK: Breath sync

    /// One breath clock drives the orb, the light and the music, so everything rises and
    /// falls together. The music swells with each inhale and changes chord on the exhale.
    private func updateBreathSync(at t: TimeInterval) {
        let state = config.breath.state(at: t)
        let exhaling = state.label == "Breathe out"
        if exhaling && !wasExhaling { exhaleCount &+= 1 }
        wasExhaling = exhaling
        engine.setMusicBreath(level: state.level, exhaleCount: exhaleCount)
        engine.setLayersBreath(level: state.level, exhaleCount: exhaleCount, exhaleSeconds: config.breath.exhale)
    }

    // MARK: Guidance

    private func processCues(at t: TimeInterval) {
        guard !cues.isEmpty else { return }
        if t >= closingStart {
            cues.removeAll { $0.section == .core }
        }
        guard !voice.isBusy, !engine.isVoicePlaying, let next = cues.first else { return }
        guard t >= next.earliest, t - lastSpeechEnd >= next.gap else { return }
        cues.removeFirst()

        var volume: Float = 0.9
        if config.mode == .sleep {
            // The voice grows gradually softer through a sleep session.
            let progress = min(1, t / max(1, closingStart))
            volume = Float(0.9 - 0.4 * progress)
        }
        let line = next.line
        if let recording = naturalVoice?.recording(for: line),
           engine.playVoice(url: recording.url, volume: volume, completion: { [weak self] in
               self?.speakingChanged(false)
           }) {
            // Playing the recorded voice.
        } else {
            voice.speak(line.text, volume: volume, rateScale: config.mode.speechRateScale)
        }
        voiceSpeaking = true
        lastSpeechEnd = t
        caption = line.text
    }

    private func speakingChanged(_ speaking: Bool) {
        voiceSpeaking = speaking
        if !speaking {
            lastSpeechEnd = displayElapsed()
            if phase == .running { caption = nil }
        }
    }

    /// Interval bells are for unguided sessions; Pomodoro rings its own bells instead.
    private var usesIntervalBells: Bool {
        !config.guided && config.intervalBells && config.pomodoro == nil
    }

    private func firstIntervalBell() -> TimeInterval {
        usesIntervalBells ? bellInterval : .infinity
    }

    /// Pomodoro: a soft bell at each change between focus and break, and the sound bed
    /// eases down to near silence for breaks (about 4 s each way). Returns the bed gain.
    private func updatePomodoro(at t: TimeInterval, dt: TimeInterval) -> Double {
        guard config.mode == .focus, let plan = config.pomodoro else { return 1 }
        let stage = plan.stage(at: t)
        if stage.index != pomodoroStageIndex {
            pomodoroStageIndex = stage.index
            engine.set(.bell, 0.45)
            engine.ringBell()
        }
        let target: Double = stage.isBreak ? 0.06 : 1
        pomodoroBed += (target - pomodoroBed) * min(1, dt / 4)
        return pomodoroBed
    }

    private func processBells(at t: TimeInterval) {
        guard t >= nextBellAt else { return }
        engine.set(.bell, 0.6)
        engine.ringBell()
        if usesIntervalBells {
            var next = (floor(t / bellInterval) + 1) * bellInterval
            if next < bellInterval { next = bellInterval }
            nextBellAt = next < config.duration - config.fadeDuration - 20 ? next : .infinity
        } else {
            nextBellAt = .infinity
        }
    }

    // MARK: Light

    private func updateTorch(at t: TimeInterval, dt: TimeInterval) {
        guard config.light == .flashlight else { return }
        if case .off = torchStatus {
            if torch.isOn { torch.turnOff() }
            return
        }
        if !safety.thermalAllowsTorch {
            shutTorchOff("Flashlight off: iPhone is warm")
            return
        }
        if safety.batteryTooLowForTorch {
            shutTorchOff("Flashlight off: battery low")
            return
        }
        if torchOnSeconds >= torchAutoOffSeconds {
            shutTorchOff("Flashlight auto-off after \(Int(torchAutoOffSeconds / 60)) min")
            return
        }
        if !appIsActive {
            torch.turnOff()
            torchLevel = 0
            setTorchStatus(.paused("Flashlight pauses while Stillwave is in the background"))
            return
        }

        let cap = torchCap * safety.torchCapFactor
        var target: Double
        switch config.lightPattern {
        case .steady:
            target = cap
        case .breathing:
            let envelope = LightSafety.breathingEnvelope(at: t, pattern: config.breath)
            let floor = 1 - LightSafety.maxModulationDepth
            target = cap * (floor + (1 - floor) * envelope)
        }
        target *= lightFade(at: t)

        let maxStep = LightSafety.maxSlewPerSecond * Double(LightSafety.absoluteMaxTorchLevel) * dt
        torchLevel += min(max(target - torchLevel, -maxStep), maxStep)
        torchLevel = min(max(torchLevel, 0), cap)

        if torch.apply(level: Float(torchLevel)) {
            setTorchStatus(.active)
        } else {
            torchLevel = 0
            setTorchStatus(.paused("Flashlight unavailable right now"))
        }
        if torch.isOn { torchOnSeconds += dt }
    }

    private func shutTorchOff(_ reason: String) {
        torch.turnOff()
        torchLevel = 0
        setTorchStatus(.off(reason))
    }

    private func setTorchStatus(_ status: TorchStatus) {
        if torchStatus != status { torchStatus = status }
    }

    // MARK: App lifecycle

    func handleScenePhase(_ scenePhase: ScenePhase) {
        switch scenePhase {
        case .active:
            appIsActive = true
        case .inactive, .background:
            appIsActive = false
            torch.turnOff()
            torchLevel = 0
        @unknown default:
            appIsActive = false
            torch.turnOff()
        }
    }

    private func loadPreferences() {
        torchCap = min(Prefs.double(Prefs.torchMaxLevel, default: Prefs.defaultTorchMaxLevel),
                       Double(LightSafety.absoluteMaxTorchLevel))
        let autoOff = Prefs.double(Prefs.torchAutoOffMinutes, default: Prefs.defaultTorchAutoOffMinutes)
        torchAutoOffSeconds = min(max(autoOff, 1), LightSafety.maxContinuousTorchMinutes) * 60
        bellInterval = max(1, Prefs.double(Prefs.bellIntervalMinutes, default: Prefs.defaultBellIntervalMinutes)) * 60
        if let every = config.bellEveryMinutes, every > 0 { bellInterval = Double(every) * 60 }
        speechRate = min(max(Prefs.double(Prefs.speechRate, default: Prefs.defaultSpeechRate), 0.6), 1.1)
        voice.rateMultiplier = Float(speechRate)
        voice.voiceIdentifier = UserDefaults.standard.string(forKey: Prefs.voiceIdentifier)
        naturalVoice = GuideVoiceChoice(storedValue: UserDefaults.standard.string(forKey: Prefs.guideVoice))
            .usableVoice(premiumActive: UserDefaults.standard.bool(forKey: Store.premiumCacheKey) || Rewards.passActiveNow()
                            || config.premiumUnlocked == true)
    }

    // MARK: System notifications

    private func installObservers() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue
            MainActor.assumeIsolated { self?.handleInterruption(typeRaw: type, optionsRaw: options) }
        })

        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue
            MainActor.assumeIsolated { self?.handleRouteChange(reasonRaw: reason) }
        })

        observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleScenePhase(.inactive) }
        })

        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleScenePhase(.active) }
        })
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
        switch type {
        case .began:
            if phase == .running {
                resumeAfterInterruption = true
                pause()
            }
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            if resumeAfterInterruption && options.contains(.shouldResume) && phase == .paused {
                resume()
            }
            resumeAfterInterruption = false
        @unknown default:
            break
        }
    }

    private func handleRouteChange(reasonRaw: UInt?) {
        updateHeadphones()
        guard let reasonRaw, let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }
        if reason == .oldDeviceUnavailable && phase == .running {
            // Headphones were unplugged: pause rather than continue through the speaker.
            pause()
            notice = "Paused because headphones were disconnected."
        }
    }

    private func updateHeadphones() {
        let headphonePorts: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP]
        let connected = AVAudioSession.sharedInstance().currentRoute.outputs.contains { headphonePorts.contains($0.portType) }
        if connected != headphonesConnected { headphonesConnected = connected }
    }

    // MARK: Lock screen

    private func installRemoteCommands() {
        guard !remoteCommandsInstalled else { return }
        remoteCommandsInstalled = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.togglePause() }
            return .success
        }
        center.stopCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.stop() }
            return .success
        }
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
    }

    private func updateNowPlaying(force: Bool) {
        let now = uptime
        guard force || now - lastNowPlayingUpdate >= 5 else { return }
        lastNowPlayingUpdate = now
        guard isActive else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: config.mode.title,
            MPMediaItemPropertyArtist: "Stillwave",
            MPMediaItemPropertyPlaybackDuration: config.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: displayElapsed(),
            MPNowPlayingInfoPropertyPlaybackRate: phase == .running ? 1.0 : 0.0,
        ]
    }
}
