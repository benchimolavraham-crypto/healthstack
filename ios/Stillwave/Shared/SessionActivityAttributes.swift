#if canImport(ActivityKit)
import ActivityKit
import Foundation

/// The Live Activity for a running session (Lock Screen and Dynamic Island).
/// Compiled into both the app, which starts, updates and ends it, and the widget extension,
/// which draws it. Nothing is sent anywhere: updates come from the app on this iPhone.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// When the session will end if it keeps playing.
        var endDate: Date
        var isPaused: Bool
        /// Time left, for showing a still clock while paused.
        var remainingSeconds: Int
        /// A short line such as "Guided · breathe 4 · 8".
        var detail: String
    }

    var mode: LaunchMode
    /// "Sleep", "Focus", "Timer", …
    var title: String
}
#endif
