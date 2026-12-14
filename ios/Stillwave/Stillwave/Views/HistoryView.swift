import SwiftUI

/// Your practice log: streaks, totals, a simple bar view and every session. On-device only.
struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var range: HistoryRange = .days
    @State private var showCount = 60

    enum HistoryRange: String, CaseIterable, Identifiable {
        case days = "Last 7 days"
        case weeks = "Last 8 weeks"
        var id: String { rawValue }
    }

    var body: some View {
        let history = model.history
        let recent: [SessionRecord] = Array(history.records.reversed())
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                statsGrid(history: history)
                Card {
                    Picker("Range", selection: $range) {
                        ForEach(HistoryRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    HistoryBarChart(bars: range == .days ? history.dailyBars() : history.weeklyBars(),
                                    tint: Theme.accent)
                }
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(text: "Sessions")
                    if recent.isEmpty {
                        Text("Finished sessions appear here. Everything stays on this iPhone.")
                            .font(Theme.body(14))
                            .foregroundStyle(Theme.secondaryText)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(recent.prefix(showCount)) { record in
                                HistoryRow(record: record)
                                    .contextMenu {
                                        Button("Delete session", role: .destructive) {
                                            model.history.delete(id: record.id)
                                        }
                                    }
                            }
                        }
                        if recent.count > showCount {
                            Button("Show more") { showCount += 60 }
                                .buttonStyle(GhostButtonStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func statsGrid(history: SessionHistory) -> some View {
        let streak = history.streakDays
        let best = history.bestStreakDays
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                HistoryStat(value: "\(streak)", label: streak == 1 ? "day streak" : "days streak")
                HistoryStat(value: "\(best)", label: "best streak")
            }
            HStack(spacing: 12) {
                HistoryStat(value: "\(history.sessionsThisWeek)", label: "sessions this week")
                HistoryStat(value: "\(history.totalMinutes)", label: "min total")
            }
        }
    }
}

private struct HistoryStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(Theme.numeric(28)).foregroundStyle(Theme.primaryText)
            Text(label).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
        .accessibilityElement(children: .combine)
    }
}

/// A plain SwiftUI bar view: no chart library needed.
struct HistoryBarChart: View {
    let bars: [HistoryBar]
    var tint: Color = Theme.accent
    private let plotHeight: CGFloat = 110

    var body: some View {
        let largest: Int = max(bars.map { $0.minutes }.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(bars) { bar in
                VStack(spacing: 6) {
                    Text(bar.minutes > 0 ? "\(bar.minutes)" : " ")
                        .font(Theme.label(10))
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(bar.minutes > 0 ? tint.opacity(0.85) : Theme.surfaceStrong)
                        .frame(height: barHeight(minutes: bar.minutes, largest: largest))
                    Text(bar.label)
                        .font(Theme.label(10))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(bar.start.formatted(date: .abbreviated, time: .omitted)): \(bar.minutes) minutes")
            }
        }
        .frame(height: plotHeight + 44, alignment: .bottom)
    }

    private func barHeight(minutes: Int, largest: Int) -> CGFloat {
        guard minutes > 0 else { return 4 }
        return max(6, plotHeight * CGFloat(minutes) / CGFloat(largest))
    }
}

private struct HistoryRow: View {
    let record: SessionRecord

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(record.mode.tint.opacity(0.22))
                    .frame(width: 38, height: 38)
                Image(systemName: record.mode.symbol)
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Theme.primaryText)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(record.mode.title).font(Theme.title(17)).foregroundStyle(Theme.primaryText)
                    Spacer()
                    Text(minutesText).font(Theme.label(12)).foregroundStyle(Theme.secondaryText)
                }
                Text(detailText)
                    .font(Theme.body(12))
                    .foregroundStyle(Theme.tertiaryText)
                if let mood = record.moodValue {
                    Chip(text: mood.title, systemImage: mood.symbol, color: Theme.accent)
                }
                if let note = record.note, !note.isEmpty {
                    Text(note)
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
        .accessibilityElement(children: .combine)
    }

    private var minutesText: String {
        record.seconds < 60 ? "<1 min" : "\(record.minutes) min"
    }

    private var detailText: String {
        let when = record.date.formatted(date: .abbreviated, time: .shortened)
        return record.completed ? when : "\(when) · ended early"
    }
}
