import SwiftUI

/// The running session: a ring that swells on the in-breath and settles on the out-breath,
/// the instruction, and the time left. The wrist taps carry it when the screen is off.
@MainActor
struct BreathingView: View {
    @Environment(BreathingSession.self) private var session
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        Group {
            if session.stage == .finished {
                summary
            } else {
                TimelineView(.animation(minimumInterval: isLuminanceReduced ? 1.0 : nil, paused: false)) { context in
                    breathing(at: context.date)
                }
            }
        }
    }

    private func breathing(at date: Date) -> some View {
        let elapsed: TimeInterval = max(0, date.timeIntervalSince(session.startDate))
        let state: (level: Double, label: String) = session.pattern.state(at: elapsed)
        let total: TimeInterval = max(1, session.totalSeconds)
        let progress: Double = min(1, elapsed / total)
        let remaining: TimeInterval = session.remaining(at: date)

        return VStack(spacing: 6) {
            ZStack {
                BreathRing(level: state.level, progress: progress, dimmed: isLuminanceReduced)
                Text(state.label)
                    .font(.system(.headline, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.label)

            HStack {
                Text(Self.clock(remaining))
                    .font(.system(.body, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(Self.clock(remaining)) left")
                Spacer()
                Button("End") {
                    session.end()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
            }
        }
        .padding(.horizontal, 4)
    }

    private var summary: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "leaf")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                Text("Nicely done")
                    .font(.system(.headline, design: .rounded))
                Text(summaryText)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Done") {
                    session.dismiss()
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var summaryText: String {
        let seconds: Int = Int(session.completedSeconds.rounded())
        let amount: String
        if seconds >= 60 {
            let minutes: Int = seconds / 60
            amount = minutes == 1 ? "1 minute" : "\(minutes) minutes"
        } else {
            amount = "\(seconds) seconds"
        }
        return "\(amount) of \(session.pattern.name.lowercased()) breathing."
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let whole: Int = Int(seconds.rounded(.up))
        let minutes: Int = whole / 60
        let rest: Int = whole % 60
        return String(format: "%d:%02d", minutes, rest)
    }
}

/// A soft disc that grows and shrinks with the breath inside a thin ring that fills as the
/// session goes on.
struct BreathRing: View {
    let level: Double
    let progress: Double
    let dimmed: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(progress))
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.accentColor.opacity(0.85), Color.accentColor.opacity(0.18)],
                        center: .center,
                        startRadius: 0,
                        endRadius: 70
                    )
                )
                .scaleEffect(CGFloat(0.35 + 0.55 * level))
                .padding(10)
                .opacity(dimmed ? 0.45 : 1)
        }
    }
}
