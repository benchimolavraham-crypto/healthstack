import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Prefs.onboardingComplete) private var onboardingComplete = false

    var body: some View {
        let session = model.session
        ZStack {
            Theme.background.ignoresSafeArea()
            if onboardingComplete {
                MainTabView()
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
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Practice", systemImage: "leaf") }
            ScienceView()
                .tabItem { Label("Evidence", systemImage: "book.closed") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
