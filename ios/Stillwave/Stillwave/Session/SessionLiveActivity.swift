import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Starts, updates and ends the session's Live Activity (Lock Screen and Dynamic Island).
/// Updates are local only (no push), and only at start, pause, resume and the end: the
/// countdown itself is drawn by the system from the end time.
final class SessionActivityController {
    #if canImport(ActivityKit)
    private var activity: Activity<SessionActivityAttributes>?
    #endif

    init() {}

    /// Brings the Live Activity in line with the session: starts one if needed, or updates it.
    @MainActor
    func sync(with session: SessionController) {
        #if canImport(ActivityKit)
        guard session.isActive, SystemIntegrationPrefs.liveActivityEnabled else {
            end()
            return
        }
        let remaining: TimeInterval = max(0, session.config.duration - session.displayElapsed())
        let state = SessionActivityAttributes.ContentState(
            endDate: Date().addingTimeInterval(remaining),
            isPaused: session.phase == .paused,
            remainingSeconds: Int(remaining.rounded(.up)),
            detail: Self.detail(for: session)
        )
        let content = ActivityContent(state: state, staleDate: state.endDate.addingTimeInterval(120))
        if let activity {
            Task { await activity.update(content) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let mode: LaunchMode = LaunchMode(rawValue: session.config.mode.rawValue) ?? .meditate
        let attributes = SessionActivityAttributes(mode: mode, title: session.playerTitle)
        do {
            activity = try Activity<SessionActivityAttributes>.request(attributes: attributes, content: content, pushType: nil)
        } catch {
            activity = nil
        }
        #endif
    }

    /// Removes the Live Activity straight away.
    @MainActor
    func end() {
        #if canImport(ActivityKit)
        guard let current = activity else { return }
        activity = nil
        Task { await current.end(nil, dismissalPolicy: .immediate) }
        #endif
    }

    /// Clears any Live Activity left behind if the app was closed mid-session.
    static func endStaleActivities() {
        #if canImport(ActivityKit)
        for leftover in Activity<SessionActivityAttributes>.activities {
            Task { await leftover.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }

    @MainActor
    private static func detail(for session: SessionController) -> String {
        let config = session.config
        var parts: [String] = [session.playerSubtitle]
        if config.pomodoro == nil {
            parts.append("breathe \(config.breath.shortLabel)")
        }
        return parts.joined(separator: " · ")
    }
}
