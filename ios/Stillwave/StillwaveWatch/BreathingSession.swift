import Foundation
import Observation
import WatchKit

/// Runs one breathing session on the watch: keeps time, taps the wrist at each change of
/// breath, and holds a mindfulness extended-runtime session so it keeps going with the
/// wrist down. Everything stays on the watch.
@MainActor
@Observable
final class BreathingSession {
    enum Stage {
        case idle, running, finished
    }

    static let minuteRange: ClosedRange<Int> = 1...20

    private(set) var stage: Stage = .idle
    private(set) var pattern: BreathPattern = .relaxed
    private(set) var totalSeconds: TimeInterval = 300
    private(set) var startDate: Date = Date()
    private(set) var completedSeconds: TimeInterval = 0
    /// Drives the full-screen breathing view. `dismiss()` resets everything else.
    var isPresented: Bool = false

    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var lastPhase: BreathPhase?
    @ObservationIgnored private var runtime: RuntimeSessionKeeper = RuntimeSessionKeeper()

    func start(pattern: BreathPattern, minutes: Int) {
        stopTicker()
        let clamped: Int = min(max(minutes, Self.minuteRange.lowerBound), Self.minuteRange.upperBound)
        self.pattern = pattern
        totalSeconds = TimeInterval(clamped * 60)
        startDate = Date()
        completedSeconds = 0
        // The start tap stands in for the first "breathe in", so the two don't collide.
        lastPhase = .inhale
        stage = .running
        isPresented = true
        runtime.begin()
        WKInterfaceDevice.current().play(.start)
        startTicker()
    }

    /// Ends early when the person taps End.
    func end() {
        guard stage == .running else { return }
        let elapsed: TimeInterval = Date().timeIntervalSince(startDate)
        finish(completed: min(max(0, elapsed), totalSeconds))
    }

    /// Closes the summary (or an unfinished session) and returns to setup.
    func dismiss() {
        if stage == .running {
            stopTicker()
            runtime.end()
        }
        stage = .idle
        isPresented = false
    }

    func remaining(at date: Date) -> TimeInterval {
        max(0, totalSeconds - date.timeIntervalSince(startDate))
    }

    // MARK: Private

    private func startTicker() {
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }

    private func tick() {
        guard stage == .running else { return }
        let elapsed: TimeInterval = Date().timeIntervalSince(startDate)
        if elapsed >= totalSeconds {
            finish(completed: totalSeconds)
            return
        }
        let phase: BreathPhase = pattern.phase(at: elapsed)
        if phase != lastPhase {
            lastPhase = phase
            playHaptic(for: phase)
        }
    }

    private func finish(completed: TimeInterval) {
        stopTicker()
        completedSeconds = completed
        stage = .finished
        WKInterfaceDevice.current().play(.stop)
        runtime.end()
    }

    private func playHaptic(for phase: BreathPhase) {
        let device: WKInterfaceDevice = WKInterfaceDevice.current()
        switch phase {
        case .inhale:
            device.play(.directionUp)
        case .exhale:
            device.play(.directionDown)
        case .holdIn, .holdOut:
            device.play(.click)
        }
    }
}

/// Owns the WKExtendedRuntimeSession. The session type (mindfulness) comes from
/// WKBackgroundModes in the watch app's Info.plist. If the session can't start (for example
/// in some simulators) the breathing still runs while the screen is on.
@MainActor
final class RuntimeSessionKeeper: NSObject, WKExtendedRuntimeSessionDelegate {
    private var session: WKExtendedRuntimeSession?

    func begin() {
        end()
        let newSession: WKExtendedRuntimeSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start()
        session = newSession
    }

    func end() {
        if let current = session {
            if current.state == .running || current.state == .scheduled {
                current.invalidate()
            }
        }
        session = nil
    }

    nonisolated func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
    }

    nonisolated func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        // Mindfulness sessions last up to an hour; ours are at most 20 minutes.
    }

    nonisolated func extendedRuntimeSession(
        _ extendedRuntimeSession: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: Error?
    ) {
        // Nothing to do: the timer works from the wall clock, so when the app comes back
        // it catches up and finishes on time.
    }
}
