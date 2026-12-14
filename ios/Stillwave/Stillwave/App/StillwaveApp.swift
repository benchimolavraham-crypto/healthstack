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
                .onOpenURL { url in model.handleOpenURL(url) }
        }
        .onChange(of: scenePhase) { _, newPhase in
            model.session.handleScenePhase(newPhase)
            if newPhase == .active { model.syncSystemIntegration() }
        }
    }
}

/// App-wide object graph. Everything is local; the only network use is Apple's StoreKit
/// for purchases (and ads for free users, once an ad SDK is added).
@MainActor
@Observable
final class AppModel {
    let safety: SafetyMonitor
    let history: SessionHistory
    let session: SessionController
    let store: Store
    let rewards: Rewards
    let ads: FullScreenAds
    let favorites: Favorites

    /// Premium features are open: a purchase or subscription, or an active day pass.
    var hasPremiumAccess: Bool { store.isPremium || rewards.passActive }

    init() {
        let safety = SafetyMonitor()
        let history = SessionHistory()
        self.safety = safety
        self.history = history
        self.session = SessionController(safety: safety, history: history)
        self.store = Store()
        self.rewards = Rewards()
        self.ads = FullScreenAds()
        self.favorites = Favorites()
        safety.start()
        connectSystemIntegration()
    }

    /// A practice asked for by Siri, Shortcuts, a widget or a link (see SystemIntegration.swift).
    /// Home opens its setup and clears this.
    var pendingLaunch: SessionMode? = nil
    /// Goes up with each such request, so the tab view can return to Practice.
    var launchRequestCount = 0
}
