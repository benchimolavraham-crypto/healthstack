import Foundation
import Observation

// MARK: - Program content

/// Marks a session as one day of a program, so finishing it can be counted.
struct ProgramDayTag: Codable, Equatable, Hashable, Identifiable {
    let program: String
    /// 0-based: day 1 is 0.
    let day: Int

    var id: String { "\(program).\(day)" }
}

/// One day of a program: a short title, an intention for the session, and the session itself.
struct ProgramDay {
    let title: String
    let intention: String
    let minutes: Int
    let beatHz: Double
    let breath: BreathPattern
    let rhythm: RhythmStyle
    let chant: ChantStyle
    /// Nil keeps the music chosen for that mode.
    var music: MusicStyle? = nil
    /// Sleep only: a bedtime story key, read instead of the body scan.
    var story: String? = nil
}

/// A short course of daily sessions that builds gently from one day to the next.
struct PracticeProgram: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let mode: SessionMode
    let days: [ProgramDay]

    /// The session for one day. It starts from the person's own saved settings for the
    /// mode (volumes, noise, light), then sets what the day is about.
    func configuration(forDay index: Int) -> SessionConfiguration {
        let day = days[min(max(0, index), days.count - 1)]
        var config: SessionConfiguration = SessionConfiguration.load(for: mode)
        config.guided = true
        config.minutes = day.minutes
        config.beatHz = day.beatHz
        config.beatJourney = true
        config.breath = day.breath
        config.rhythm = mode.rhythmStyles.contains(day.rhythm) ? day.rhythm : mode.defaultRhythm
        config.chant = day.chant
        if let music = day.music, mode.musicStyles.contains(music) { config.music = music }
        config.story = mode == .sleep ? day.story : nil
        config.pomodoro = nil
        config.isTimer = nil
        config.bellEveryMinutes = nil
        config.premiumUnlocked = nil
        config.programDay = ProgramDayTag(program: id, day: index)
        return config
    }
}

enum ProgramCatalog {
    static let all: [PracticeProgram] = [sleepReset, stressReset, focusBuilder]

    static func program(id: String) -> PracticeProgram? {
        all.first { $0.id == id }
    }

    static let sleepReset = PracticeProgram(
        id: "sleepReset",
        title: "7-day sleep reset",
        subtitle: "A calmer way into the night, one evening at a time.",
        mode: .sleep,
        days: [
            ProgramDay(title: "Arrive", intention: "Tonight, simply practise lying down and letting the day go.",
                       minutes: 20, beatHz: 4, breath: .relaxed, rhythm: .heartbeat, chant: .off),
            ProgramDay(title: "Longer breaths out", intention: "Let each breath out be a little longer than the breath in.",
                       minutes: 20, beatHz: 3, breath: .sleep, rhythm: .heartbeat, chant: .off),
            ProgramDay(title: "Heavy and warm", intention: "Notice the places where the bed is holding you.",
                       minutes: 25, beatHz: 3, breath: .sleep, rhythm: .heartbeat, chant: .choir),
            ProgramDay(title: "A story to drift on", intention: "Let a story carry your attention gently away from the day.",
                       minutes: 30, beatHz: 2.5, breath: .sleep, rhythm: .heartbeat, chant: .choir, story: "train"),
            ProgramDay(title: "Thoughts like clouds", intention: "When thoughts come, let them pass without following them.",
                       minutes: 30, beatHz: 2.5, breath: .sleep, rhythm: .heartbeat, chant: .choir),
            ProgramDay(title: "After the rain", intention: "Rest your attention on small, quiet details.",
                       minutes: 30, beatHz: 2, breath: .sleep, rhythm: .heartbeat, chant: .choir, story: "garden"),
            ProgramDay(title: "Your own wind-down", intention: "Keep what helped this week, and let the rest go.",
                       minutes: 45, beatHz: 2, breath: .sleep, rhythm: .heartbeat, chant: .choir),
        ]
    )

    static let stressReset = PracticeProgram(
        id: "stressReset",
        title: "7-day stress reset",
        subtitle: "Short daily pauses to breathe out and come back to the ground.",
        mode: .stressRelief,
        days: [
            ProgramDay(title: "Pause", intention: "Notice that you can stop for a few minutes, even on a busy day.",
                       minutes: 5, beatHz: 10, breath: .relaxed, rhythm: .off, chant: .off),
            ProgramDay(title: "The long exhale", intention: "Let the breath out take its time.",
                       minutes: 8, beatHz: 10, breath: .relaxed, rhythm: .heartbeat, chant: .off),
            ProgramDay(title: "Feet on the ground", intention: "Feel what is solid underneath you right now.",
                       minutes: 10, beatHz: 9, breath: .resonance, rhythm: .heartbeat, chant: .off),
            ProgramDay(title: "Soft shoulders", intention: "Find one place that is holding on, and let it soften.",
                       minutes: 10, beatHz: 8, breath: .sleep, rhythm: .heartbeat, chant: .choir),
            ProgramDay(title: "A steady square", intention: "Breathe in an even square: in, hold, out, hold.",
                       minutes: 12, beatHz: 8, breath: .box, rhythm: .tribal, chant: .choir),
            ProgramDay(title: "Kindness for a hard moment", intention: "Offer yourself the patience you would offer a friend.",
                       minutes: 15, beatHz: 7, breath: .relaxed, rhythm: .heartbeat, chant: .choir),
            ProgramDay(title: "Your calm toolkit", intention: "Bring together the pauses and breaths that worked for you.",
                       minutes: 15, beatHz: 7, breath: .resonance, rhythm: .heartbeat, chant: .choir),
        ]
    )

    static let focusBuilder = PracticeProgram(
        id: "focusBuilder",
        title: "5-day focus builder",
        subtitle: "Build up to a long, calm block of focused work.",
        mode: .focus,
        days: [
            ProgramDay(title: "One thing", intention: "Pick one small task and give it your full attention.",
                       minutes: 15, beatHz: 14, breath: .resonance, rhythm: .off, chant: .off, music: .ambient),
            ProgramDay(title: "Settle, then begin", intention: "Take a breath before you start, and let the sound hold you steady.",
                       minutes: 20, beatHz: 15, breath: .resonance, rhythm: .off, chant: .off, music: .ambient),
            ProgramDay(title: "A full block", intention: "Twenty-five minutes on one task, then a real break.",
                       minutes: 25, beatHz: 16, breath: .resonance, rhythm: .tribal, chant: .off),
            ProgramDay(title: "Noticing the pull", intention: "When a distraction tugs at you, notice it, and come back.",
                       minutes: 30, beatHz: 16, breath: .resonance, rhythm: .tribal, chant: .off),
            ProgramDay(title: "Deep work", intention: "One long, unhurried stretch of focus on something that matters to you.",
                       minutes: 45, beatHz: 16, breath: .resonance, rhythm: .tribal, chant: .off),
        ]
    )
}

// MARK: - Progress (stored on this iPhone only)

enum ProgramDayStatus: Equatable {
    /// Finished; can be played again.
    case done
    /// The next day, open now.
    case ready
    /// The next day, but today's day is already done: it opens tomorrow.
    case tomorrow
    /// Further ahead.
    case later
}

/// Which program days are finished. One new day opens per calendar day.
/// Kept in UserDefaults, separate from the session history.
@MainActor
@Observable
final class ProgramProgress {
    static let shared = ProgramProgress()

    private struct Record: Codable {
        var completed: [Int]
        var lastCompleted: Date?
    }

    private static let storageKey = "programs.progress.v1"
    private var records: [String: Record]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([String: Record].self, from: data) {
            records = decoded
        } else {
            records = [:]
        }
    }

    func completedCount(_ program: PracticeProgram) -> Int {
        let done: [Int] = records[program.id]?.completed ?? []
        return done.filter { $0 >= 0 && $0 < program.days.count }.count
    }

    func isFinished(_ program: PracticeProgram) -> Bool {
        completedCount(program) >= program.days.count
    }

    func hasStarted(_ program: PracticeProgram) -> Bool {
        completedCount(program) > 0
    }

    /// The first day not yet finished, or nil when the program is complete.
    func nextDay(_ program: PracticeProgram) -> Int? {
        let done: [Int] = records[program.id]?.completed ?? []
        return program.days.indices.first { !done.contains($0) }
    }

    func status(_ program: PracticeProgram, day: Int, now: Date = Date()) -> ProgramDayStatus {
        let record = records[program.id]
        if record?.completed.contains(day) == true { return .done }
        guard day == nextDay(program) else { return .later }
        if let last = record?.lastCompleted, Calendar.current.isDate(last, inSameDayAs: now) {
            return .tomorrow
        }
        return .ready
    }

    /// The program to show on Home: the one in progress that was used most recently.
    var current: PracticeProgram? {
        let active: [PracticeProgram] = ProgramCatalog.all.filter { hasStarted($0) && !isFinished($0) }
        return active.max { lhs, rhs in
            (records[lhs.id]?.lastCompleted ?? .distantPast) < (records[rhs.id]?.lastCompleted ?? .distantPast)
        }
    }

    /// Called when a program day's session finishes normally. Playing a finished day
    /// again doesn't count as a new day.
    func markCompleted(_ tag: ProgramDayTag) {
        guard let program = ProgramCatalog.program(id: tag.program),
              program.days.indices.contains(tag.day) else { return }
        var record = records[tag.program] ?? Record(completed: [], lastCompleted: nil)
        guard !record.completed.contains(tag.day) else { return }
        record.completed.append(tag.day)
        record.lastCompleted = Date()
        records[tag.program] = record
        save()
    }

    /// Clears a program's progress so it can be taken again from day 1.
    func restart(_ program: PracticeProgram) {
        records[program.id] = nil
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
