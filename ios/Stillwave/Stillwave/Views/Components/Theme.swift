import SwiftUI

enum Theme {
    static let background = Color(red: 0.016, green: 0.016, blue: 0.03)
    static let surface = Color.white.opacity(0.045)
    static let surfaceStrong = Color.white.opacity(0.08)
    static let stroke = Color.white.opacity(0.08)
    static let primaryText = Color.white.opacity(0.92)
    static let secondaryText = Color.white.opacity(0.58)
    static let tertiaryText = Color.white.opacity(0.36)
    static let accent = Color(red: 0.76, green: 0.72, blue: 1.0)
    static let danger = Color(red: 1.0, green: 0.45, blue: 0.45)
    static let warning = Color(red: 1.0, green: 0.78, blue: 0.45)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .light, design: .serif) }
    static func title(_ size: CGFloat = 22) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static func body(_ size: CGFloat = 15) -> Font { .system(size: size, weight: .regular, design: .rounded) }
    static func label(_ size: CGFloat = 12) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
    static func numeric(_ size: CGFloat) -> Font { .system(size: size, weight: .ultraLight, design: .rounded).monospacedDigit() }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Theme.stroke, lineWidth: 0.5)
                    )
            )
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(Theme.label(11))
            .tracking(1.6)
            .foregroundStyle(Theme.tertiaryText)
    }
}

struct Chip: View {
    let text: String
    var systemImage: String?
    var color: Color = Theme.secondaryText

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 11, weight: .semibold)) }
            Text(text).font(Theme.label(11))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}

/// Labelled slider used in setup and the mixer.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step: Double? = nil
    var valueText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                Spacer()
                if let valueText {
                    Text(valueText).font(Theme.label(12)).foregroundStyle(Theme.tertiaryText).monospacedDigit()
                }
            }
            if let step {
                Slider(value: $value, in: range, step: step)
            } else {
                Slider(value: $value, in: range)
            }
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(16))
            .foregroundStyle(Color.black.opacity(0.85))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(Capsule().fill(tint))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(15))
            .foregroundStyle(Theme.primaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(Theme.surfaceStrong))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

func formatClock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    if s >= 3600 {
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    return String(format: "%d:%02d", s / 60, s % 60)
}
