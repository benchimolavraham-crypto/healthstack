import SwiftUI

/// The central orb. `level` (0…1) comes from the breathing pattern, so its motion is
/// always a slow, smooth swell, never a flash.
struct BreathingOrb: View {
    let colors: [Color]
    let level: Double
    var intensity: Double = 1

    var body: some View {
        let scale = 0.72 + 0.28 * level
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [colors[0].opacity(0.35 * intensity), .clear],
                                   center: .center, startRadius: 10, endRadius: 190)
                )
                .scaleEffect(scale * 1.25)
                .blur(radius: 30)

            Circle()
                .fill(
                    RadialGradient(colors: [colors[0].opacity(0.95), colors[1].opacity(0.9)],
                                   center: UnitPoint(x: 0.4, y: 0.35), startRadius: 4, endRadius: 140)
                )
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
                .frame(width: 200, height: 200)
                .scaleEffect(scale)
                .opacity(0.55 + 0.45 * intensity)
                .shadow(color: colors[0].opacity(0.45 * intensity), radius: 40)
        }
        .frame(width: 300, height: 300)
        .accessibilityHidden(true)
    }
}

/// Full-screen ambient glow for "Screen glow" mode: a dim, slowly breathing wash of colour.
struct AmbientGlow: View {
    let color: Color
    let level: Double

    var body: some View {
        RadialGradient(colors: [color.opacity(0.10 + 0.22 * level), .clear],
                       center: .center, startRadius: 0, endRadius: 520)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
