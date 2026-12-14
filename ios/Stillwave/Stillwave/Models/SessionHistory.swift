import Foundation
import Observation

/// An optional one-tap answer to "How do you feel now?" after a session.
enum Mood: Int, CaseIterable, Identifiable, Codable {
    case tense = 1
    case restless = 2
    case okay = 3
    case lighter = 4
    case calm = 5

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .tense: return "Tense"
        case .restless: return "Restless"
        case .okay: return "Okay"
        case .lighter: return "Lighter"
        case .calm: return "Calm"
        }
    }

    var symbol: String {
        switch self {
        case .tense: return "cloud.rain"
        case .restless: return "wind"
        case .okay: return "cloud"
        case .lighter: return "cloud.sun"
        case .calm: return "sun.max"
        }
    }
}

struct SessionRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    /// When the session finished.
    var date: Date
    var mode: SessionMode
    var plannedMinutes: Int
    var seconds: Double
    /// True when the session ran to the end; false when it was ended early.
    var completed: Bool
    /// Optional check-in after the session (raw value of `Mood`). Older records have none.
    var mood: Int?
    /// Optional short note written after the session.
    var note: String?

    var moodValue: Mood? { mood.flatMap { Mood(rawValue: $0) } }
    var minutes: Int { Int((seconds / 60).rounded()) }
    var startDate: Date { date.addingTimeInterval(-seconds) }
}

/// One bar of the history chart.
struct HistoryBar: Identifiable, Equatable {
    let start: Date
    let label: String
    let minutes: Int
    var id: Date { start }
}

/// Local-only practice log, stored in UserDefaults. Nothing leaves the device.
@MainActor
@Observable
final class SessionHistory {
    private(set) var records: [SessionRecord] = []
    @ObservationIgnored private let key = "history.v1"

    /// Longest note kept with a record.
    static let maxNoteLength = 280

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([SessionRecord].self, from: data) {
            records = decoded
        }
    }

    func record(_ record: SessionRecord) {
        records.append(record)
        if records.count > 2000 { records.removeFirst(records.count - 2000) }
        save()
        // Optional, opt-in: mirror the time into Apple Health as Mindful Minutes.
        AppleHealth.saveMindfulSessionIfEnabled(start: record.startDate, end: record.date)
    }

    /// Adds (or clears) the optional after-session check-in for a record.
    func setCheckIn(for id: UUID, mood: Mood?, note: String?) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        records[index].mood = mood?.rawValue
        let trimmed = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        records[index].note = trimmed.isEmpty ? nil : String(trimmed.prefix(Self.maxNoteLength))
        save()
    }

    func record(withID id: UUID) -> SessionRecord? {
        records.first { $0.id == id }
    }

    func delete(id: UUID) {
        records.removeAll { $0.id == id }
        save()
    }

    func clear() {
        records = []
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: Totals

    var totalMinutes: Int {
        Int((records.reduce(0) { $0 + $1.seconds } / 60).rounded())
    }

    private var weekStart: Date { Date().addingTimeInterval(-7 * 24 * 3600) }

    /// Minutes in the last 7 days.
    var minutesThisWeek: Int {
        let start = weekStart
        let seconds = records.filter { $0.date >= start }.reduce(0) { $0 + $1.seconds }
        return Int((seconds / 60).rounded())
    }

    /// Sessions in the last 7 days.
    var sessionsThisWeek: Int {
        let start = weekStart
        return records.filter { $0.date >= start }.count
    }

    // MARK: Streaks

    /// Days with at least one minute of practice.
    private var practiceDays: Set<Date> {
        let calendar = Calendar.current
        return Set(records.filter { $0.seconds >= 60 }.map { calendar.startOfDay(for: $0.date) })
    }

    /// Consecutive days (ending today or yesterday) with at least one minute of practice.
    var streakDays: Int {
        let calendar = Calendar.current
        let days = practiceDays
        var day = calendar.startOfDay(for: Date())
        if !days.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), days.contains(yesterday) else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    /// The longest run of consecutive practice days ever recorded.
    var bestStreakDays: Int {
        let calendar = Calendar.current
        let days = practiceDays.sorted()
        var best = 0
        var run = 0
        var previous: Date?
        for day in days {
            if let previous, let next = calendar.date(byAdding: .day, value: 1, to: previous),
               calendar.isDate(next, inSameDayAs: day) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return max(best, streakDays)
    }

    // MARK: Chart data

    /// Minutes per day for the last 7 days, oldest first, ending today.
    func dailyBars() -> [HistoryBar] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEEE")
        var bars: [HistoryBar] = []
        for offset in stride(from: 6, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
            let seconds = records.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.seconds }
            bars.append(HistoryBar(start: start, label: formatter.string(from: start),
                                   minutes: Int((seconds / 60).rounded())))
        }
        return bars
    }

    /// Minutes per week for the last 8 weeks, oldest first, ending with the current week.
    func weeklyBars() -> [HistoryBar] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        var bars: [HistoryBar] = []
        for offset in stride(from: 7, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { continue }
            let seconds = records.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.seconds }
            bars.append(HistoryBar(start: start, label: formatter.string(from: start),
                                   minutes: Int((seconds / 60).rounded())))
        }
        return bars
    }
}
