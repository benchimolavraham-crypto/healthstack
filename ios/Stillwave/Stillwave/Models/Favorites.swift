import Foundation
import Observation

/// A saved setup the user can start again from Home.
struct FavoriteMix: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var config: SessionConfiguration
    var created: Date

    var mode: SessionMode { config.mode }

    /// "25 min" or "4 × 25 min"
    var detail: String {
        if config.mode == .focus, let plan = config.pomodoro {
            return plan.cycles > 1 ? "\(plan.cycles) × \(plan.focusMinutes) min" : "\(plan.focusMinutes) min"
        }
        return "\(config.minutes) min"
    }
}

/// Saved mixes, kept as JSON in UserDefaults on this iPhone only.
/// Free users can keep up to `freeLimit`; Premium has no limit. Nothing is ever deleted
/// if Premium lapses: only adding more is paused.
@MainActor
@Observable
final class Favorites {
    static let freeLimit = 3
    static let maxNameLength = 40
    private static let storageKey = "favorites.v1"

    private(set) var items: [FavoriteMix] = []

    init() {
        load()
    }

    func canAdd(premium: Bool) -> Bool {
        premium || items.count < Self.freeLimit
    }

    /// Saves the setup under `name`. One-off fields (a spent credit, a program day, the
    /// timer flag) are left out, and the flashlight is never stored: it is chosen afresh each time.
    @discardableResult
    func add(name: String, config: SessionConfiguration) -> FavoriteMix {
        let favorite = FavoriteMix(id: UUID(), name: Self.clean(name, fallback: Self.suggestedName(for: config)),
                                   config: Self.storable(config), created: Date())
        items.append(favorite)
        persist()
        return favorite
    }

    func rename(_ id: UUID, to name: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].name = Self.clean(name, fallback: items[index].name)
        persist()
    }

    func delete(_ id: UUID) {
        items.removeAll { $0.id == id }
        persist()
    }

    static func suggestedName(for config: SessionConfiguration) -> String {
        if config.mode == .focus, let plan = config.pomodoro {
            return "Focus · \(plan.focusMinutes)/\(plan.breakMinutes)"
        }
        return "\(config.mode.title) · \(config.minutes) min"
    }

    /// The configuration to open in setup: checked against what this mode allows now.
    static func restorable(_ favorite: FavoriteMix) -> SessionConfiguration {
        var config = favorite.config
        let mode = config.mode
        if config.light == .flashlight { config.light = .off }
        if !mode.musicStyles.contains(config.music) { config.music = mode.defaultMusic }
        if !mode.rhythmStyles.contains(config.rhythm) { config.rhythm = mode.defaultRhythm }
        if mode != .focus { config.pomodoro = nil }
        if let story = config.story, mode != .sleep || ScriptLibrary.story(key: story) == nil { config.story = nil }
        config.premiumUnlocked = nil
        config.programDay = nil
        config.isTimer = nil
        return config
    }

    // MARK: Private

    private static func storable(_ config: SessionConfiguration) -> SessionConfiguration {
        var copy = config
        copy.premiumUnlocked = nil
        copy.programDay = nil
        copy.isTimer = nil
        if copy.light == .flashlight { copy.light = .off }
        return copy
    }

    private static func clean(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }
        return String(trimmed.prefix(maxNameLength))
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([FavoriteMix].self, from: data) else { return }
        items = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
