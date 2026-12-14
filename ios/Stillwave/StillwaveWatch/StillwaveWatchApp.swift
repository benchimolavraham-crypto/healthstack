import SwiftUI

/// Stillwave on Apple Watch: paced breathing with a ring and gentle taps on the wrist.
/// It works on its own, with no connection to the iPhone, no account and no network.
@main
struct StillwaveWatchApp: App {
    @State private var session: BreathingSession = BreathingSession()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchSetupView()
            }
            .environment(session)
        }
    }
}
