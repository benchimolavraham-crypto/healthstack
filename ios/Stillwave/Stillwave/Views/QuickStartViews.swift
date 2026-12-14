import SwiftUI

// MARK: - Player helpers

extension SessionController {
    /// The current Pomodoro stage, for Focus sessions run in rounds.
    func pomodoroStage(at t: TimeInterval) -> PomodoroPlan.Stage? {
        guard config.mode == .focus, let plan = config.pomodoro else { return nil }
        return plan.stage(at: t)
    }

    /// The big clock: time left in the session, or in the current block for Pomodoro.
    func clockSeconds(at t: TimeInterval) -> Int {
        if let stage = pomodoroStage(at: t) {
            let left: Double = (stage.endsAt - t).rounded(.up)
            return max(0, Int(left))
        }
        return remainingSeconds
    }

    var playerTitle: String { config.isTimer == true ? "Timer" : config.mode.title }

    var playerSubtitle: String {
        if config.mode == .focus && config.pomodoro != nil { return "Pomodoro" }
        if config.isTimer == true {
            if config.intervalBells, let every = config.bellEveryMinutes, every > 0 {
                return "Bell every \(every) min"
            }
            return "Unguided"
        }
        if let story = ScriptLibrary.story(for: config) { return story.title }
        return config.guided ? "Guided" : "Unguided"
    }
}

// MARK: - Quick start row (Home)

/// One compact row on Home: the meditation timer, then any saved favorites.
/// Tap a favorite to open its setup; press and hold to rename or delete it.
struct QuickStartRow: View {
    @Environment(AppModel.self) private var model
    @State private var showTimer = false
    @State private var openFavorite: FavoriteMix?
    @State private var pendingStart: SessionConfiguration?
    @State private var renaming: FavoriteMix?
    @State private var renameText = ""

    var body: some View {
        let favorites = model.favorites.items
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Quick start")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button { showTimer = true } label: {
                        QuickTile(symbol: "timer", title: "Timer", detail: "Silence and bells",
                                  tint: SessionMode.meditate.tint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the meditation timer")

                    ForEach(favorites) { favorite in
                        Button { openFavorite = favorite } label: {
                            QuickTile(symbol: favorite.mode.symbol, title: favorite.name,
                                      detail: favorite.detail, tint: favorite.mode.tint)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens this saved setup. Press and hold to rename or delete.")
                        .contextMenu {
                            Button {
                                renameText = favorite.name
                                renaming = favorite
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                model.favorites.delete(favorite.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }

                    if favorites.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "star")
                                .font(.system(size: 13, weight: .light))
                            Text("Save a setup as a favorite\nand it will wait here.")
                                .font(Theme.body(12))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.horizontal, 14)
                        .frame(height: 64)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Theme.stroke, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showTimer, onDismiss: startPendingSession) {
            TimerSetupView { config in pendingStart = config }
                .environment(model)
                .preferredColorScheme(.dark)
        }
        .sheet(item: $openFavorite, onDismiss: startPendingSession) { favorite in
            SessionSetupView(mode: favorite.mode, initial: Favorites.restorable(favorite),
                             favoriteName: favorite.name) { config in
                pendingStart = config
            }
            .environment(model)
        }
        .alert("Rename favorite", isPresented: renameAlertShown) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let id = renaming?.id { model.favorites.rename(id, to: renameText) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private var renameAlertShown: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { shown in if !shown { renaming = nil } })
    }

    private func startPendingSession() {
        guard let config = pendingStart else { return }
        pendingStart = nil
        model.session.start(config)
    }
}

private struct QuickTile: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(0.16)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.label(14))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text(detail)
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 64)
        .frame(minWidth: 120, maxWidth: 200, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 0.5))
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Meditation timer

/// What plays under the timer, if anything.
enum TimerBed: String, CaseIterable, Identifiable {
    case silence, rain, surf, bowls

    var id: String { rawValue }

    var title: String {
        switch self {
        case .silence: return "Silence"
        case .rain: return "Soft rain"
        case .surf: return "Deep surf"
        case .bowls: return "Bowls"
        }
    }

    var detail: String {
        switch self {
        case .silence: return "Nothing but the bells."
        case .rain: return "Quiet pink noise, like steady rain."
        case .surf: return "Low brown noise, like distant surf."
        case .bowls: return "A soft drone with an occasional singing bowl."
        }
    }
}

enum TimerSettings {
    static let minutesKey = "timer.minutes"
    static let bedKey = "timer.bed"
    static let bellKey = "timer.bellEveryMinutes"

    static let durationOptions: [Int] = [5, 10, 15, 20, 30, 45, 60]
    /// 0 means no interval bells.
    static let bellOptions: [Int] = [0, 1, 2, 5, 10]

    /// An unguided session: a bell to begin, optional bells along the way, a bell to end.
    static func configuration(minutes: Int, bed: TimerBed, bellEvery: Int) -> SessionConfiguration {
        var config = SessionConfiguration.defaults(for: .meditate)
        config.guided = false
        config.minutes = min(180, max(1, minutes))
        config.binauralEnabled = false
        config.beatJourney = false
        config.noise = .off
        config.music = .off
        config.rhythm = .off
        config.chant = .off
        config.light = .off
        config.fadeMinutes = bed == .silence ? 0 : 0.5
        switch bed {
        case .silence:
            break
        case .rain:
            config.noise = .pink
            config.noiseLevel = 0.3
        case .surf:
            config.noise = .brown
            config.noiseLevel = 0.35
        case .bowls:
            config.music = .bowls
            config.musicLevel = 0.45
        }
        config.intervalBells = bellEvery > 0
        config.bellEveryMinutes = bellEvery > 0 ? bellEvery : nil
        config.isTimer = true
        return config
    }
}

struct TimerSetupView: View {
    let onBegin: (SessionConfiguration) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @AppStorage(TimerSettings.minutesKey) private var minutes: Int = 10
    @AppStorage(TimerSettings.bedKey) private var bed: TimerBed = .silence
    @AppStorage(TimerSettings.bellKey) private var bellEvery: Int = 0
    @State private var showUnlock = false
    @State private var beginAfterUnlock: Bool?

    private var tint: Color { SessionMode.meditate.tint }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "timer")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(tint)
                        Text("Timer").font(Theme.display(34)).foregroundStyle(Theme.primaryText)
                        Text("Sit on your own. A bell to begin, a bell to end, and nothing in between unless you ask for it.")
                            .font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.top, 8)

                    Card {
                        HStack {
                            SectionLabel(text: "Duration")
                            Spacer()
                            Text("\(minutes) min").font(Theme.label(14)).foregroundStyle(Theme.primaryText)
                        }
                        ChipRow(options: TimerSettings.durationOptions, selection: $minutes, tint: tint) { "\($0)" }
                        Stepper(value: $minutes, in: 1...180) {
                            Text("Fine-tune").font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                        }
                        if !model.hasPremiumAccess {
                            Text(freeLimitNote)
                                .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                        }
                    }

                    Card {
                        SectionLabel(text: "Sound")
                        ChipRow(options: TimerBed.allCases, selection: $bed, tint: tint) { $0.title }
                        Text(bed.detail).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }

                    Card {
                        SectionLabel(text: "Interval bells")
                        ChipRow(options: TimerSettings.bellOptions, selection: $bellEvery, tint: tint) { minutes in
                            minutes == 0 ? "Off" : "\(minutes) min"
                        }
                        Text(bellNote)
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }

                    Button("Begin") { tryBegin() }
                        .buttonStyle(PrimaryButtonStyle(tint: tint))
                        .padding(.top, 6)
                }
                .padding(20)
            }
            .background(
                ZStack {
                    Theme.background
                    LinearGradient(colors: [tint.opacity(0.22), .clear], startPoint: .top, endPoint: .center)
                }
                .ignoresSafeArea()
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .sheet(isPresented: $showUnlock, onDismiss: {
            guard let unlocked = beginAfterUnlock else { return }
            beginAfterUnlock = nil
            begin(unlocked: unlocked)
        }) {
            LongSessionUnlockView(minutes: minutes, voiceName: nil, tint: tint) { unlocked in
                if !unlocked { minutes = min(minutes, Rewards.freeMinuteLimit) }
                beginAfterUnlock = unlocked
            }
            .environment(model)
            .preferredColorScheme(.dark)
        }
    }

    private var freeLimitNote: String {
        let extra: String = model.ads.rewardedAvailable ? " or credits from short videos" : ""
        return "Free sessions are up to \(Rewards.freeMinuteLimit) min. Longer ones come with Premium\(extra)."
    }

    private var bellNote: String {
        if bellEvery == 0 { return "Only the opening and closing bells." }
        let unit: String = bellEvery == 1 ? "minute" : "\(bellEvery) minutes"
        return "A soft bell every \(unit), to bring you back if you drift."
    }

    private func tryBegin() {
        if minutes > Rewards.freeMinuteLimit && !model.hasPremiumAccess {
            showUnlock = true
        } else {
            begin()
        }
    }

    private func begin(unlocked: Bool = false) {
        var config = TimerSettings.configuration(minutes: minutes, bed: bed, bellEvery: bellEvery)
        config.premiumUnlocked = unlocked ? true : nil
        onBegin(config)
        dismiss()
    }
}

// MARK: - Pomodoro (Focus setup)

/// Turns Focus into rounds: 25 / 5 or 50 / 10, one to four rounds.
struct PomodoroCard: View {
    @Binding var config: SessionConfiguration
    let tint: Color
    let showsFreeLimit: Bool

    var body: some View {
        Card {
            SectionLabel(text: "Pomodoro")
            Toggle(isOn: enabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Work in rounds").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
                    Text("Focus blocks with short breaks between them.")
                        .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                }
            }
            if let plan = config.pomodoro {
                Text("Focus / break (min)").font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                ChipRow(options: PomodoroPlan.focusOptions, selection: focusMinutes, tint: tint) { focus in
                    "\(focus) / \(PomodoroPlan.breakMinutes(forFocus: focus))"
                }
                Text("Rounds").font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                ChipRow(options: PomodoroPlan.cycleOptions, selection: cycles, tint: tint) { "\($0)" }
                Text("\(plan.summary): \(Self.lengthText(plan.totalMinutes)) in all. A soft bell marks each change, and the sound sinks almost to silence during breaks. Rounds run without voice guidance.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                if showsFreeLimit && plan.totalMinutes > Rewards.freeMinuteLimit {
                    Text("Free sessions are up to \(Rewards.freeMinuteLimit) min, so one round of 25 / 5 is free. Longer runs come with Premium or credits.")
                        .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                }
            }
        }
    }

    private var enabled: Binding<Bool> {
        Binding(
            get: { config.pomodoro != nil },
            set: { on in
                if on {
                    apply(config.pomodoro ?? PomodoroPlan.standard)
                    config.guided = false
                } else {
                    config.pomodoro = nil
                    config.minutes = config.mode.defaultMinutes
                }
            }
        )
    }

    private var focusMinutes: Binding<Int> {
        Binding(
            get: { config.pomodoro?.focusMinutes ?? PomodoroPlan.standard.focusMinutes },
            set: { focus in
                var plan = config.pomodoro ?? PomodoroPlan.standard
                plan.focusMinutes = focus
                plan.breakMinutes = PomodoroPlan.breakMinutes(forFocus: focus)
                apply(plan)
            }
        )
    }

    private var cycles: Binding<Int> {
        Binding(
            get: { config.pomodoro?.cycles ?? PomodoroPlan.standard.cycles },
            set: { count in
                var plan = config.pomodoro ?? PomodoroPlan.standard
                plan.cycles = count
                apply(plan)
            }
        )
    }

    private func apply(_ plan: PomodoroPlan) {
        config.pomodoro = plan
        config.minutes = plan.totalMinutes
    }

    private static func lengthText(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

// MARK: - Save as favorite (session setup)

/// Saves the current setup to Home. Free users keep up to three; Premium has no limit.
struct SaveFavoriteButton: View {
    let config: SessionConfiguration
    let tint: Color

    @Environment(AppModel.self) private var model
    @State private var askName = false
    @State private var name = ""
    @State private var showLimit = false
    @State private var showPaywall = false
    @State private var savedName: String?

    var body: some View {
        Button {
            if model.favorites.canAdd(premium: model.hasPremiumAccess) {
                name = Favorites.suggestedName(for: config)
                askName = true
            } else {
                showLimit = true
            }
        } label: {
            Label(buttonTitle, systemImage: buttonSymbol)
        }
        .buttonStyle(GhostButtonStyle())
        .accessibilityHint("Keeps this setup on the Home screen")
        .alert("Save as favorite", isPresented: $askName) {
            TextField("Name", text: $name)
            Button("Save") {
                let saved = model.favorites.add(name: name, config: config)
                savedName = saved.name
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It will appear on Home, ready to start.")
        }
        .alert("Your favorites are full", isPresented: $showLimit) {
            Button("See Premium") { showPaywall = true }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("The free version keeps \(Favorites.freeLimit) favorites. Premium keeps as many as you like. You can also press and hold a favorite on Home to rename or delete it.")
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView().environment(model).preferredColorScheme(.dark)
        }
        .onChange(of: config) { _, _ in savedName = nil }
    }

    private var buttonTitle: String { savedName == nil ? "Save as favorite" : "Saved to Home" }
    private var buttonSymbol: String { savedName == nil ? "star" : "star.fill" }
}
