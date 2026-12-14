import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Prefs.onboardingComplete) private var onboardingComplete = false
    @AppStorage(SafetyScreening.versionKey) private var safetyVersion = 0
    @AppStorage(Prefs.quizComplete) private var quizComplete = false
    @State private var screenshotUnlock = false

    var body: some View {
        let session = model.session
        ZStack {
            Theme.background.ignoresSafeArea()
            if onboardingComplete && safetyVersion >= SafetyScreening.currentVersion {
                if quizComplete {
                    MainTabView()
                } else {
                    // Only after the safety check, which always comes first.
                    PersonalQuizView(isFirstRun: true) { quizComplete = true }
                }
            } else if onboardingComplete {
                SafetyScreeningView { safetyVersion = SafetyScreening.currentVersion }
            } else {
                OnboardingView { onboardingComplete = true }
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { session.isPresentingPlayer },
            set: { presented in if !presented { session.dismiss() } }
        )) {
            PlayerView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        .task {
            #if DEBUG
            // Debug-only hook used by CI to screenshot the player without UI automation.
            if ProcessInfo.processInfo.arguments.contains("-screenshotPlayer") {
                var config = SessionConfiguration.defaults(for: .sleep)
                config.light = .screen
                model.session.start(config)
            }
            if ProcessInfo.processInfo.arguments.contains("-screenshotUnlock") {
                screenshotUnlock = true
            }
            #endif
        }
        .sheet(isPresented: $screenshotUnlock) {
            LongSessionUnlockView(minutes: 60, voiceName: nil, tint: SessionMode.sleep.tint) { _ in }
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = MainTabView.initialTab

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Practice", systemImage: "leaf") }
                .tag(0)
            ScienceView()
                .tabItem { Label("Evidence", systemImage: "book.closed") }
                .tag(1)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(2)
        }
        // Siri, a widget or a link asked for a practice: show Practice, where its setup opens.
        .onChange(of: model.launchRequestCount) { _, _ in tab = 0 }
    }

    private static var initialTab: Int {
        #if DEBUG
        // Debug-only: `-screenshotTab 1` opens a given tab (used by CI screenshots).
        return UserDefaults.standard.integer(forKey: "screenshotTab")
        #else
        return 0
        #endif
    }
}
