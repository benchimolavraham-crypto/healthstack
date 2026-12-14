import Foundation
import SwiftUI

// Compiled into both the app and the StillwaveWidgets extension (see the "Shared" folder in
// the Xcode project). Keep it free of app-only types.

// MARK: - Practices, as widgets, controls, Siri and links name them

/// The five practices. Raw values match `SessionMode` in the app, so the two map one to one.
enum LaunchMode: String, CaseIterable, Codable, Hashable {
    case sleep
    case stressRelief
    case focus
    case meditate
    case deepRelaxation

    var title: String {
        switch self {
        case .sleep: return "Sleep"
        case .stressRelief: return "Stress Relief"
        case .focus: return "Focus"
        case .meditate: return "Meditate"
        case .deepRelaxation: return "Deep Relaxation"
        }
    }

    /// A shorter name for small spaces (Lock Screen widgets, the Dynamic Island).
    var shortTitle: String {
        switch self {
        case .stressRelief: return "Stress"
        case .deepRelaxation: return "Relax"
        default: return title
        }
    }

    var symbol: String {
        switch self {
        case .sleep: return "moon.stars"
        case .stressRelief: return "wind"
        case .focus: return "scope"
        case .meditate: return "leaf"
        case .deepRelaxation: return "water.waves"
        }
    }

    /// The same two colours as the app's mode gradients.
    var colors: [Color] {
        switch self {
        case .meditate: return [Color(red: 0.45, green: 0.38, blue: 0.86), Color(red: 0.12, green: 0.09, blue: 0.30)]
        case .sleep: return [Color(red: 0.22, green: 0.29, blue: 0.62), Color(red: 0.04, green: 0.06, blue: 0.18)]
        case .deepRelaxation: return [Color(red: 0.18, green: 0.56, blue: 0.58), Color(red: 0.03, green: 0.15, blue: 0.18)]
        case .stressRelief: return [Color(red: 0.84, green: 0.50, blue: 0.47), Color(red: 0.26, green: 0.09, blue: 0.13)]
        case .focus: return [Color(red: 0.88, green: 0.68, blue: 0.36), Color(red: 0.26, green: 0.17, blue: 0.06)]
        }
    }

    var tint: Color { colors[0] }

    /// Reads a mode from a link, accepting a few short forms ("stress", "deep", "relax").
    init?(linkValue: String) {
        switch linkValue.lowercased() {
        case "sleep": self = .sleep
        case "stress", "stressrelief", "stress-relief", "stress_relief": self = .stressRelief
        case "focus": self = .focus
        case "meditate", "meditation": self = .meditate
        case "deep", "relax", "deeprelaxation", "deep-relaxation", "deep_relaxation": self = .deepRelaxation
        default: return nil
        }
    }
}

// MARK: - Links

/// `stillwave://start?mode=sleep` opens the setup for that practice with its last settings.
/// `stillwave://home` just opens the app.
enum StillwaveLink {
    static let scheme = "stillwave"

    static func start(_ mode: LaunchMode) -> URL {
        URL(string: "\(scheme)://start?mode=\(mode.rawValue)") ?? home
    }

    static let home: URL = URL(string: "stillwave://home") ?? URL(fileURLWithPath: "/")

    /// The practice a link asks for, if it is a start link.
    static func mode(from url: URL) -> LaunchMode? {
        guard url.scheme?.lowercased() == scheme, url.host?.lowercased() == "start" else { return nil }
        let items: [URLQueryItem] = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let value = items.first(where: { $0.name == "mode" })?.value else { return nil }
        return LaunchMode(linkValue: value)
    }
}

// MARK: - App Group storage

/// A few numbers the app shares with its widgets through the App Group container.
/// Nothing here leaves the iPhone.
enum SharedStore {
    /// "group.<bundle id>", read from the `StillwaveAppGroup` key in each target's Info.plist.
    static var groupID: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "StillwaveAppGroup") as? String,
              value.hasPrefix("group."), !value.contains("$(") else { return nil }
        return value
    }

    static var defaults: UserDefaults? {
        guard let groupID else { return nil }
        return UserDefaults(suiteName: groupID)
    }

    private static let streakKey = "shared.streakDays"
    private static let lastPracticeKey = "shared.lastPracticeDay"
    private static let weekMinutesKey = "shared.minutesThisWeek"

    struct Snapshot: Equatable {
        var streakDays: Int
        /// The last day with at least a minute of practice.
        var lastPracticeDay: Date?
        var minutesThisWeek: Int

        static let empty = Snapshot(streakDays: 0, lastPracticeDay: nil, minutesThisWeek: 0)

        /// The streak as it stands on `now`: it lapses once a whole day passes without practice.
        func currentStreak(now: Date = Date()) -> Int {
            guard let last = lastPracticeDay, streakDays > 0 else { return 0 }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: now)
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return streakDays }
            return calendar.startOfDay(for: last) >= yesterday ? streakDays : 0
        }
    }

    static func readSnapshot() -> Snapshot {
        guard let defaults else { return .empty }
        let last = defaults.object(forKey: lastPracticeKey) as? Date
        return Snapshot(streakDays: defaults.integer(forKey: streakKey),
                        lastPracticeDay: last,
                        minutesThisWeek: defaults.integer(forKey: weekMinutesKey))
    }

    static func writeSnapshot(_ snapshot: Snapshot) {
        guard let defaults else { return }
        defaults.set(snapshot.streakDays, forKey: streakKey)
        defaults.set(snapshot.minutesThisWeek, forKey: weekMinutesKey)
        if let last = snapshot.lastPracticeDay {
            defaults.set(last, forKey: lastPracticeKey)
        } else {
            defaults.removeObject(forKey: lastPracticeKey)
        }
    }
}

// MARK: - Launch requests (Siri, Shortcuts, Control Center)

/// Carries "start this practice" from an App Intent to the app. When the intent runs inside
/// the app, the handler the app installs is called directly; otherwise the request waits in
/// shared storage until the app next becomes active.
enum LaunchRequests {
    @MainActor static var handler: (@MainActor (LaunchMode) -> Void)?

    private static let modeKey = "shared.pendingLaunchMode"
    private static let dateKey = "shared.pendingLaunchDate"

    @MainActor
    static func submit(_ mode: LaunchMode) {
        if let handler {
            handler(mode)
            return
        }
        let now: Double = Date().timeIntervalSince1970
        for store in stores {
            store.set(mode.rawValue, forKey: modeKey)
            store.set(now, forKey: dateKey)
        }
    }

    /// A request made in the last few minutes, if any. Reading it clears it.
    static func takePending(maxAge: TimeInterval = 300) -> LaunchMode? {
        var found: LaunchMode?
        let now: Double = Date().timeIntervalSince1970
        for store in stores {
            if let raw = store.string(forKey: modeKey), let mode = LaunchMode(rawValue: raw),
               now - store.double(forKey: dateKey) <= maxAge, found == nil {
                found = mode
            }
            store.removeObject(forKey: modeKey)
            store.removeObject(forKey: dateKey)
        }
        return found
    }

    private static var stores: [UserDefaults] {
        var result: [UserDefaults] = [UserDefaults.standard]
        if let shared = SharedStore.defaults { result.append(shared) }
        return result
    }
}

// MARK: - Widget kinds

enum WidgetKinds {
    static let quickStart = "StillwaveQuickStart"
    static let sleepControl = "StillwaveStartSleepControl"
}
