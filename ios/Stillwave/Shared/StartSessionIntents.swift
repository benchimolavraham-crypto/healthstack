import AppIntents
import Foundation

// "Start …" actions for Siri, the Shortcuts app, Spotlight and (on iOS 18) Control Center.
// Each one opens Stillwave on the setup for that practice, filled in with the settings used
// last time, so starting is one more tap. Compiled into the app and the widget extension;
// with `openAppWhenRun` the system runs them in the app.

struct StartSleepIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Sleep"
    static var description = IntentDescription("Opens Stillwave ready to begin a Sleep session with your last settings.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequests.submit(.sleep)
        return .result()
    }
}

struct StartStressReliefIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Stress Relief"
    static var description = IntentDescription("Opens Stillwave ready to begin a Stress Relief session with your last settings.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequests.submit(.stressRelief)
        return .result()
    }
}

struct StartFocusIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Focus"
    static var description = IntentDescription("Opens Stillwave ready to begin a Focus session with your last settings.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequests.submit(.focus)
        return .result()
    }
}

struct StartMeditateIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Meditate"
    static var description = IntentDescription("Opens Stillwave ready to begin a meditation with your last settings.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequests.submit(.meditate)
        return .result()
    }
}

struct StartDeepRelaxationIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Deep Relaxation"
    static var description = IntentDescription("Opens Stillwave ready to begin a Deep Relaxation session with your last settings.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequests.submit(.deepRelaxation)
        return .result()
    }
}
