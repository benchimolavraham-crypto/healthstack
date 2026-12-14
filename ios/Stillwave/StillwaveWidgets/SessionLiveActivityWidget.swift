import ActivityKit
import SwiftUI
import WidgetKit

/// The Lock Screen and Dynamic Island view of a running session: the practice, the time
/// left (counted down by the system, so the app never has to wake to update it) and a
/// short line about the session. Tapping it returns to Stillwave.
struct SessionLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            SessionLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color(red: 0.03, green: 0.03, blue: 0.07).opacity(0.85))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(StillwaveLink.home)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(context.attributes.title)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: context.attributes.mode.symbol)
                            .foregroundStyle(context.attributes.mode.tint)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RemainingTimeText(state: context.state)
                        .font(.system(size: 22, weight: .light, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.isPaused ? "Paused" : context.state.detail)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: context.attributes.mode.symbol)
                    .foregroundStyle(context.attributes.mode.tint)
            } compactTrailing: {
                RemainingTimeText(state: context.state)
                    .font(.system(size: 14, weight: .medium, design: .rounded).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.attributes.mode.symbol)
                    .foregroundStyle(context.attributes.mode.tint)
            }
            .widgetURL(StillwaveLink.home)
            .keylineTint(context.attributes.mode.tint)
        }
    }
}

/// Counts down to the end while playing; shows the time left, still, while paused.
struct RemainingTimeText: View {
    let state: SessionActivityAttributes.ContentState

    var body: some View {
        if state.isPaused {
            Text(Self.clock(state.remainingSeconds))
        } else {
            let now = Date()
            let end: Date = state.endDate > now ? state.endDate : now
            Text(timerInterval: now...end, countsDown: true)
        }
    }

    static func clock(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
        return String(format: "%d:%02d", minutes, secs)
    }
}

struct SessionLockScreenView: View {
    let attributes: SessionActivityAttributes
    let state: SessionActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: attributes.mode.colors, center: UnitPoint(x: 0.35, y: 0.3),
                                         startRadius: 2, endRadius: 26))
                    .frame(width: 40, height: 40)
                Image(systemName: attributes.mode.symbol)
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(.white.opacity(0.92))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(attributes.title)
                    .font(.system(size: 17, weight: .regular, design: .serif))
                    .foregroundStyle(.white.opacity(0.92))
                Text(state.isPaused ? "Paused" : state.detail)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            RemainingTimeText(state: state)
                .font(.system(size: 28, weight: .light, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.92))
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}
