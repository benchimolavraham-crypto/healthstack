import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Configuration: which practice the widget starts

enum WidgetPractice: String, AppEnum {
    case sleep
    case stressRelief
    case focus
    case meditate
    case deepRelaxation

    static var typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "Practice")

    static var caseDisplayRepresentations: [WidgetPractice: DisplayRepresentation] = [
        .sleep: DisplayRepresentation(title: "Sleep"),
        .stressRelief: DisplayRepresentation(title: "Stress Relief"),
        .focus: DisplayRepresentation(title: "Focus"),
        .meditate: DisplayRepresentation(title: "Meditate"),
        .deepRelaxation: DisplayRepresentation(title: "Deep Relaxation")
    ]

    var launchMode: LaunchMode { LaunchMode(rawValue: rawValue) ?? .sleep }
}

struct QuickStartConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Quick start"
    static var description = IntentDescription("Shows your streak and opens the practice you choose.")

    @Parameter(title: "Practice", default: .sleep)
    var practice: WidgetPractice
}

// MARK: - Timeline

struct QuickStartEntry: TimelineEntry {
    let date: Date
    let streak: Int
    let minutesThisWeek: Int
    let mode: LaunchMode
}

struct QuickStartProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuickStartEntry {
        QuickStartEntry(date: Date(), streak: 3, minutesThisWeek: 45, mode: .sleep)
    }

    func snapshot(for configuration: QuickStartConfiguration, in context: Context) async -> QuickStartEntry {
        if context.isPreview {
            return QuickStartEntry(date: Date(), streak: 3, minutesThisWeek: 45, mode: configuration.practice.launchMode)
        }
        return entry(for: configuration, at: Date())
    }

    func timeline(for configuration: QuickStartConfiguration, in context: Context) async -> Timeline<QuickStartEntry> {
        let now = Date()
        var entries: [QuickStartEntry] = [entry(for: configuration, at: now)]
        // Redraw just after midnight, when a streak can lapse. The app refreshes the widget
        // itself whenever a session is recorded.
        let calendar = Calendar.current
        let tomorrow: Date = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
        let dayAfter: Date = calendar.date(byAdding: .day, value: 1, to: tomorrow) ?? tomorrow.addingTimeInterval(86_400)
        entries.append(entry(for: configuration, at: tomorrow.addingTimeInterval(60)))
        entries.append(entry(for: configuration, at: dayAfter.addingTimeInterval(60)))
        return Timeline(entries: entries, policy: .after(dayAfter.addingTimeInterval(120)))
    }

    private func entry(for configuration: QuickStartConfiguration, at date: Date) -> QuickStartEntry {
        let snapshot = SharedStore.readSnapshot()
        return QuickStartEntry(date: date,
                               streak: snapshot.currentStreak(now: date),
                               minutesThisWeek: snapshot.minutesThisWeek,
                               mode: configuration.practice.launchMode)
    }
}

// MARK: - Widget

struct QuickStartWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.quickStart, intent: QuickStartConfiguration.self, provider: QuickStartProvider()) { entry in
            QuickStartWidgetView(entry: entry)
        }
        .configurationDisplayName("Stillwave")
        .description("Your streak, and one tap into the practice you choose.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct QuickStartWidgetView: View {
    let entry: QuickStartEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(StillwaveLink.start(entry.mode))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            circular
        case .accessoryRectangular:
            rectangular
        default:
            small
        }
    }

    private var streakLabel: String {
        entry.streak == 1 ? "day in a row" : "days in a row"
    }

    // MARK: Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "flame")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("Stillwave")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
            Text("\(entry.streak)")
                .font(.system(size: 40, weight: .light, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.95))
                .minimumScaleFactor(0.6)
            Text(entry.streak == 0 ? "Start a streak today" : streakLabel)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Image(systemName: entry.mode.symbol)
                    .font(.system(size: 12, weight: .regular))
                Text(entry.mode.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(.white.opacity(0.95))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(.white.opacity(0.16)))
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: entry.mode.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stillwave. \(entry.streak) \(streakLabel). Opens \(entry.mode.title).")
    }

    // MARK: Lock Screen

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: entry.mode.symbol)
                    .font(.system(size: 13, weight: .medium))
                Text("\(entry.streak)")
                    .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.6)
            }
        }
        .widgetAccentable()
        .containerBackground(for: .widget) { Color.clear }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.streak) \(streakLabel). Opens \(entry.mode.title).")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Stillwave")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .widgetAccentable()
            Text(entry.streak == 0 ? "Start a streak today" : "\(entry.streak) \(streakLabel)")
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .lineLimit(1)
            Label(entry.mode.title, systemImage: entry.mode.symbol)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { Color.clear }
    }
}
