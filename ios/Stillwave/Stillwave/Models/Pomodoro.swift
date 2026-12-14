import Foundation

/// Rounds of focus with short breaks between them (the Pomodoro technique).
/// There is no break after the last round: the session ends with the closing bell.
struct PomodoroPlan: Codable, Equatable, Hashable {
    var focusMinutes: Int
    var breakMinutes: Int
    var cycles: Int

    static let standard = PomodoroPlan(focusMinutes: 25, breakMinutes: 5, cycles: 4)

    /// The two block lengths offered: 25 / 5 and 50 / 10.
    static let focusOptions: [Int] = [25, 50]
    static let cycleOptions: [Int] = [1, 2, 3, 4]

    static func breakMinutes(forFocus focus: Int) -> Int { focus >= 50 ? 10 : 5 }

    private var focusSeconds: TimeInterval { Double(max(1, focusMinutes)) * 60 }
    private var breakSeconds: TimeInterval { Double(max(0, breakMinutes)) * 60 }
    private var roundCount: Int { max(1, cycles) }

    /// Focus rounds plus the breaks between them.
    var totalMinutes: Int {
        roundCount * max(1, focusMinutes) + (roundCount - 1) * max(0, breakMinutes)
    }

    /// "4 × 25 min focus, 5 min breaks"
    var summary: String {
        if roundCount == 1 { return "1 round of \(max(1, focusMinutes)) min focus" }
        return "\(roundCount) × \(max(1, focusMinutes)) min focus, \(max(0, breakMinutes)) min breaks"
    }

    struct Stage: Equatable {
        /// 0, 1, 2, … in order: focus 1, break, focus 2, break, …
        let index: Int
        /// 1-based focus round (for a break, the round that just ended).
        let round: Int
        let rounds: Int
        let isBreak: Bool
        /// Session time at which this stage ends.
        let endsAt: TimeInterval

        var label: String { isBreak ? "Break" : "Focus \(round) of \(rounds)" }
    }

    func stage(at t: TimeInterval) -> Stage {
        let focus = focusSeconds
        let rest = breakSeconds
        let n = roundCount
        let length = focus + rest
        let time = max(0, t)
        let cycle = min(n - 1, Int(time / length))
        let within = time - Double(cycle) * length
        let start = Double(cycle) * length
        if within < focus || cycle == n - 1 {
            return Stage(index: cycle * 2, round: cycle + 1, rounds: n, isBreak: false, endsAt: start + focus)
        }
        return Stage(index: cycle * 2 + 1, round: cycle + 1, rounds: n, isBreak: true, endsAt: start + length)
    }
}
