import AppIntents
import Foundation
import SwiftUI
import WidgetKit

// Siri, Shortcuts, widgets, links and the Live Activity. Everything here runs on this
// iPhone; the widgets read a few numbers the app writes to its App Group container.

enum SystemIntegrationPrefs {
    /// Show a countdown on the Lock Screen and in the Dynamic Island while a session plays.
    static let liveActivity = "liveActivityEnabled"

    static var liveActivityEnabled: Bool {
        UserDefaults.standard.object(forKey: liveActivity) as? Bool ?? true
    }
}

// MARK: - Launch requests

extension AppModel {
    /// Called once at the end of `init`.
    func connectSystemIntegration() {
        LaunchRequests.handler = { [weak self] mode in
            self?.requestLaunch(mode)
        }
        if let pending = LaunchRequests.takePending() { requestLaunch(pending) }
        WidgetBridge.publish(history)
        SessionActivityController.endStaleActivities()
    }

    /// Siri, a Shortcut, a widget or a link asked for a practice. Home opens its setup,
    /// filled in with the last settings, as soon as it is on screen (after onboarding and
    /// the safety check, which always come first).
    func requestLaunch(_ mode: LaunchMode) {
        guard let sessionMode = SessionMode(rawValue: mode.rawValue) else { return }
        pendingLaunch = sessionMode
        launchRequestCount += 1
    }

    func handleOpenURL(_ url: URL) {
        if let mode = StillwaveLink.mode(from: url) { requestLaunch(mode) }
    }

    /// When the app comes to the foreground: pick up a request left by a control or widget,
    /// and refresh the widgets' streak.
    func syncSystemIntegration() {
        if let pending = LaunchRequests.takePending() { requestLaunch(pending) }
        WidgetBridge.publish(history)
    }
}

// MARK: - Widgets

@MainActor
enum WidgetBridge {
    /// Writes the streak for the widgets and asks them to redraw if it changed.
    static func publish(_ history: SessionHistory) {
        var lastDay: Date?
        for record in history.records where record.seconds >= 60 {
            if lastDay == nil || record.date > (lastDay ?? .distantPast) { lastDay = record.date }
        }
        let snapshot = SharedStore.Snapshot(streakDays: history.streakDays,
                                            lastPracticeDay: lastDay,
                                            minutesThisWeek: history.minutesThisWeek)
        guard snapshot != SharedStore.readSnapshot() else { return }
        SharedStore.writeSnapshot(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Siri and Shortcuts

struct StillwaveShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSleepIntent(),
            phrases: [
                "Start sleep in \(.applicationName)",
                "Start a sleep session in \(.applicationName)",
                "Help me sleep with \(.applicationName)"
            ],
            shortTitle: "Start Sleep",
            systemImageName: "moon.stars"
        )
        AppShortcut(
            intent: StartStressReliefIntent(),
            phrases: [
                "Start stress relief in \(.applicationName)",
                "Start a stress relief session in \(.applicationName)"
            ],
            shortTitle: "Start Stress Relief",
            systemImageName: "wind"
        )
        AppShortcut(
            intent: StartFocusIntent(),
            phrases: [
                "Start focus in \(.applicationName)",
                "Start a focus session in \(.applicationName)"
            ],
            shortTitle: "Start Focus",
            systemImageName: "scope"
        )
        AppShortcut(
            intent: StartMeditateIntent(),
            phrases: [
                "Start meditating in \(.applicationName)",
                "Start a meditation in \(.applicationName)",
                "Meditate with \(.applicationName)"
            ],
            shortTitle: "Start Meditate",
            systemImageName: "leaf"
        )
        AppShortcut(
            intent: StartDeepRelaxationIntent(),
            phrases: [
                "Start deep relaxation in \(.applicationName)",
                "Start a deep relaxation session in \(.applicationName)"
            ],
            shortTitle: "Start Deep Relaxation",
            systemImageName: "water.waves"
        )
    }
}

// MARK: - Settings

/// One small section in Settings: the Lock Screen countdown switch and a note on Siri,
/// widgets and Control Center.
struct SystemSettingsSection: View {
    @AppStorage(SystemIntegrationPrefs.liveActivity) private var liveActivity = true

    var body: some View {
        Section {
            Toggle("Countdown on Lock Screen", isOn: $liveActivity)
        } header: {
            Text("Lock Screen, widgets & Siri")
        } footer: {
            Text("While a session plays, a quiet countdown can sit on the Lock Screen and in the Dynamic Island. You can also say \u{201C}Start sleep in Stillwave\u{201D} to Siri, add Stillwave widgets to your Home Screen or Lock Screen, and on iOS 18 add Start Sleep to Control Center. All of it stays on this iPhone.")
        }
    }
}
