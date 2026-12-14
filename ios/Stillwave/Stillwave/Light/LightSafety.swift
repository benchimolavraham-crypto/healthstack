import Foundation

/// Hard limits for every light effect in the app. These are compile-time constants on
/// purpose: no setting, mode or script can exceed them.
///
/// Rationale (see SCIENCE.md):
/// * Photosensitive seizures are provoked by flashes roughly in the 3–60 Hz range
///   (most strongly ~15–25 Hz). WCAG 2.3.1 treats more than three flashes per second as
///   hazardous. Stillwave's slowest-allowed light change is one full cycle every 5 s
///   (0.2 Hz), 15× below that threshold, and the waveform is a smooth raised cosine
///   with a limited depth, so it never forms a "flash" (an abrupt on/off pair).
/// * Lumenate-style stroboscopic stimulation (typically ~3–20 Hz, eyes closed) is NOT
///   implemented. Its subjective visual effects are documented, but its benefits are
///   unvalidated and it overlaps the seizure-provoking band.
enum LightSafety {
    /// Absolute ceiling for torch intensity (fraction of the LED's maximum).
    static let absoluteMaxTorchLevel: Float = 0.5
    /// Below this the torch is switched fully off rather than driven at a tiny level.
    static let minimumTorchLevel: Float = 0.01
    /// The fastest permitted modulation of any light (Hz). 0.2 Hz = one cycle per 5 s.
    static let maximumModulationHz: Double = 0.2
    /// Breathing light never dims below (1 − depth) of its current ceiling.
    static let maxModulationDepth: Double = 0.6
    /// Max change of torch level per second, as a fraction of `absoluteMaxTorchLevel`.
    static let maxSlewPerSecond: Double = 0.35
    /// The torch switches off below this battery level unless charging.
    static let lowBatteryCutoff: Float = 0.15
    /// Upper bound for the user-configurable continuous torch time.
    static let maxContinuousTorchMinutes: Double = 30

    /// Smooth 0…1 envelope that follows the breathing pattern, slowed down if
    /// necessary so that it never exceeds `maximumModulationHz`.
    static func breathingEnvelope(at time: TimeInterval, pattern: BreathPattern) -> Double {
        let minimumPeriod = 1.0 / maximumModulationHz
        let scale = pattern.cycle < minimumPeriod ? pattern.cycle / minimumPeriod : 1.0
        return pattern.state(at: time * scale).level
    }

    /// Ease-in-out curve used for light fade-outs.
    static func smoothstep(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
