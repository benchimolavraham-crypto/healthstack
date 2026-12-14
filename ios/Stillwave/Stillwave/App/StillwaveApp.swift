import SwiftUI

@main
struct StillwaveApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
        .onChange(of: scenePhase) { _, newPhase in
            model.session.handleScenePhase(newPhase)
        }
    }
}

/// App-wide object graph. Everything is local; there is no networking code in the app.
@MainActor
@Observable
final class AppModel {
    let safety: SafetyMonitor
    let history: SessionHistory
    let session: SessionController

    init() {
        let safety = SafetyMonitor()
        let history = SessionHistory()
        self.safety = safety
        self.history = history
        self.session = SessionController(safety: safety, history: history)
        safety.start()
    }
}
