import Foundation
import Observation

struct SessionRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var mode: SessionMode
    var plannedMinutes: Int
    var seconds: Double
    var completed: Bool
}

/// Local-only practice log, stored in UserDefaults. Nothing leaves the device.
@MainActor
@Observable
final class SessionHistory {
    private(set) var records: [SessionRecord] = []
    @ObservationIgnored private let key = "history.v1"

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

    var totalMinutes: Int {
        Int((records.reduce(0) { $0 + $1.seconds } / 60).rounded())
    }

    var minutesThisWeek: Int {
        let start = Date().addingTimeInterval(-7 * 24 * 3600)
        let seconds = records.filter { $0.date >= start }.reduce(0) { $0 + $1.seconds }
        return Int((seconds / 60).rounded())
    }

    /// Consecutive days (ending today or yesterday) with at least one minute of practice.
    var streakDays: Int {
        let calendar = Calendar.current
        let days = Set(records.filter { $0.seconds >= 60 }.map { calendar.startOfDay(for: $0.date) })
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
}
