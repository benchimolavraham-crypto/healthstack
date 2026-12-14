import Foundation

/// The four breathing patterns, copied from the iPhone app's `BreathPattern`
/// (Models/SessionMode.swift) so the watch app stands on its own. Keep the numbers in step.
struct BreathPattern: Codable, Hashable, Identifiable {
    var name: String
    var inhale: Double
    var holdIn: Double
    var exhale: Double
    var holdOut: Double

    var id: String { name }
    var cycle: Double { inhale + holdIn + exhale + holdOut }
    var breathsPerMinute: Double { 60 / cycle }

    var shortLabel: String {
        let phases: [Double] = [inhale, holdIn, exhale, holdOut]
        var parts: [String] = []
        for seconds in phases where seconds > 0 {
            if seconds.rounded() == seconds {
                parts.append(String(Int(seconds)))
            } else {
                parts.append(String(format: "%.1f", seconds))
            }
        }
        return parts.joined(separator: " · ")
    }

    static let relaxed = BreathPattern(name: "Relaxed", inhale: 4, holdIn: 0, exhale: 6, holdOut: 0)
    static let sleep = BreathPattern(name: "Sleep", inhale: 4, holdIn: 0, exhale: 8, holdOut: 0)
    static let resonance = BreathPattern(name: "Resonance", inhale: 5, holdIn: 0, exhale: 5, holdOut: 0)
    static let box = BreathPattern(name: "Box", inhale: 4, holdIn: 4, exhale: 4, holdOut: 4)
    static let all: [BreathPattern] = [.relaxed, .sleep, .resonance, .box]

    static func named(_ name: String) -> BreathPattern {
        for pattern in all where pattern.name == name {
            return pattern
        }
        return .relaxed
    }

    /// Level 0…1 (raised-cosine, never a step) and the matching instruction.
    func state(at time: TimeInterval) -> (level: Double, label: String) {
        guard cycle > 0 else { return (0.5, "") }
        let u = time.truncatingRemainder(dividingBy: cycle)
        if u < inhale {
            return (0.5 - 0.5 * cos(.pi * u / inhale), "Breathe in")
        }
        if u < inhale + holdIn {
            return (1, "Hold")
        }
        if u < inhale + holdIn + exhale {
            let x = (u - inhale - holdIn) / exhale
            return (0.5 + 0.5 * cos(.pi * x), "Breathe out")
        }
        return (0, "Rest")
    }

    /// Which part of the breath `time` falls in. Zero-length parts are skipped naturally.
    func phase(at time: TimeInterval) -> BreathPhase {
        guard cycle > 0 else { return .inhale }
        let u = time.truncatingRemainder(dividingBy: cycle)
        if u < inhale { return .inhale }
        if u < inhale + holdIn { return .holdIn }
        if u < inhale + holdIn + exhale { return .exhale }
        return .holdOut
    }
}

enum BreathPhase: Int {
    case inhale, holdIn, exhale, holdOut
}
