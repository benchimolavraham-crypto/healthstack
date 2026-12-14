import SwiftUI

// MARK: - Home row

/// One compact row on Home that opens the programs. Shows the program in progress, if any.
struct ProgramsHomeRow: View {
    var body: some View {
        let progress = ProgramProgress.shared
        let current: PracticeProgram? = progress.current
        HStack(spacing: 14) {
            Image(systemName: "calendar")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(current?.mode.tint ?? Theme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(current?.title ?? "Programs").font(Theme.label(15)).foregroundStyle(Theme.primaryText)
                Text(subtitle(current: current, progress: progress))
                    .font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Theme.tertiaryText)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.stroke)))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the multi-day programs")
    }

    private func subtitle(current: PracticeProgram?, progress: ProgramProgress) -> String {
        guard let program = current, let next = progress.nextDay(program) else {
            return "Short daily courses for sleep, stress and focus"
        }
        let day = "Day \(next + 1) of \(program.days.count)"
        switch progress.status(program, day: next) {
        case .tomorrow: return "\(day) opens tomorrow"
        default: return "\(day) is ready"
        }
    }
}

// MARK: - Programs list

struct ProgramsView: View {
    var body: some View {
        let progress = ProgramProgress.shared
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Programs").font(Theme.display(34)).foregroundStyle(Theme.primaryText)
                    Text("A few minutes each day, building gently. One new day opens each day, and day 1 of every program is free.")
                        .font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
                }
                .padding(.top, 8)
                ForEach(ProgramCatalog.all) { program in
                    NavigationLink {
                        ProgramDetailView(program: program)
                    } label: {
                        ProgramCard(program: program, done: progress.completedCount(program))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        // Home hides its navigation bar; pushed screens need it back for the back button.
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct ProgramCard: View {
    let program: PracticeProgram
    let done: Int

    var body: some View {
        let total = program.days.count
        let fraction: CGFloat = total > 0 ? CGFloat(done) / CGFloat(total) : 0
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: program.mode.symbol)
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(program.mode.tint)
                Text(program.title).font(Theme.title(20)).foregroundStyle(Theme.primaryText)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.tertiaryText)
            }
            Text(program.subtitle).font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 10) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceStrong).frame(height: 6)
                    GeometryReader { geometry in
                        Capsule().fill(program.mode.tint)
                            .frame(width: geometry.size.width * fraction, height: 6)
                    }
                    .frame(height: 6)
                }
                Text(done >= total ? "Complete" : "\(done) of \(total) days")
                    .font(Theme.label(12)).foregroundStyle(Theme.tertiaryText)
                    .fixedSize()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [program.mode.tint.opacity(0.14), Theme.surface],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 0.5))
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - One program

struct ProgramDetailView: View {
    let program: PracticeProgram

    @Environment(AppModel.self) private var model
    @State private var unlocking: ProgramDayTag?
    @State private var pendingStart: SessionConfiguration?
    @State private var confirmRestart = false

    var body: some View {
        let progress = ProgramProgress.shared
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: program.mode.symbol)
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(program.mode.tint)
                    Text(program.title).font(Theme.display(32)).foregroundStyle(Theme.primaryText)
                    Text(program.subtitle).font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
                }
                .padding(.top, 8)

                nextCard(progress: progress)

                Card {
                    SectionLabel(text: "Days")
                    ForEach(Array(program.days.enumerated()), id: \.offset) { item in
                        dayRow(index: item.offset, day: item.element, status: progress.status(program, day: item.offset))
                        if item.offset < program.days.count - 1 {
                            Divider().overlay(Theme.stroke)
                        }
                    }
                }

                if progress.hasStarted(program) {
                    Button("Start this program again") { confirmRestart = true }
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .background(
            ZStack {
                Theme.background
                LinearGradient(colors: [program.mode.tint.opacity(0.18), .clear], startPoint: .top, endPoint: .center)
            }
            .ignoresSafeArea()
        )
        .navigationBarTitleDisplayMode(.inline)
        // Home hides its navigation bar; pushed screens need it back for the back button.
        .toolbar(.visible, for: .navigationBar)
        .confirmationDialog("Start again from day 1?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Start again", role: .destructive) { progress.restart(program) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your finished days in this program will be cleared. Your session history stays as it is.")
        }
        .sheet(item: $unlocking, onDismiss: startPending) { tag in
            ProgramDayUnlockView(dayNumber: tag.day + 1, tint: program.mode.tint) { unlocked in
                if unlocked {
                    var config = program.configuration(forDay: tag.day)
                    config.premiumUnlocked = true
                    pendingStart = config
                }
            }
            .environment(model)
            .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder
    private func nextCard(progress: ProgramProgress) -> some View {
        if let next = progress.nextDay(program) {
            let day = program.days[next]
            let status = progress.status(program, day: next)
            Card {
                SectionLabel(text: "Day \(next + 1) of \(program.days.count)")
                Text(day.title).font(Theme.title(24)).foregroundStyle(Theme.primaryText)
                Text(day.intention).font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
                Text(detail(for: day)).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                if status == .ready {
                    Button(needsUnlock(day: next) ? "Unlock day \(next + 1)" : "Begin day \(next + 1)") { begin(day: next) }
                        .buttonStyle(PrimaryButtonStyle(tint: program.mode.tint))
                } else {
                    Label("Today's day is done. Day \(next + 1) opens tomorrow.", systemImage: "moon.zzz")
                        .font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                }
            }
        } else {
            Card {
                SectionLabel(text: "Complete")
                Text("You finished every day.").font(Theme.title(22)).foregroundStyle(Theme.primaryText)
                Text("Play any day again whenever you like, or keep going with your own sessions from Home.")
                    .font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func dayRow(index: Int, day: ProgramDay, status: ProgramDayStatus) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(status == .done ? program.mode.tint.opacity(0.85) : Theme.surfaceStrong)
                    .frame(width: 30, height: 30)
                if status == .done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.8))
                } else {
                    Text("\(index + 1)").font(Theme.label(13))
                        .foregroundStyle(status == .ready ? Theme.primaryText : Theme.tertiaryText)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(day.title).font(Theme.body(15))
                    .foregroundStyle(status == .later ? Theme.secondaryText : Theme.primaryText)
                Text(day.intention).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                Text(detail(for: day)).font(Theme.label(11)).foregroundStyle(Theme.tertiaryText)
            }
            Spacer(minLength: 6)
            if status == .done {
                Button { begin(day: index) } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play day \(index + 1) again")
            } else if needsUnlock(day: index) {
                Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                    .padding(.top, 8)
                    .accessibilityLabel("Premium")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func detail(for day: ProgramDay) -> String {
        var parts: [String] = ["\(day.minutes) min"]
        if let key = day.story, let story = ScriptLibrary.story(key: key) {
            parts.append("Story: \(story.title)")
        }
        parts.append("\(day.breath.name) breathing")
        return parts.joined(separator: " · ")
    }

    /// Day 1 is free. Other days need Premium, a day pass, or credits.
    private func needsUnlock(day index: Int) -> Bool {
        index > 0 && !model.hasPremiumAccess
    }

    private func begin(day index: Int) {
        guard !model.session.isActive else { return }
        if needsUnlock(day: index) {
            unlocking = ProgramDayTag(program: program.id, day: index)
        } else {
            model.session.start(program.configuration(forDay: index))
        }
    }

    private func startPending() {
        guard let config = pendingStart else { return }
        pendingStart = nil
        model.session.start(config)
    }
}

// MARK: - Unlock

/// Shown when a free user begins day 2 or later of a program: credits, Premium or not now.
/// The same rules as a long session (`Rewards.sessionCost` credits unlock one session).
struct ProgramDayUnlockView: View {
    let dayNumber: Int
    let tint: Color
    /// Called with true once the day is unlocked; not called when the person backs out.
    let onUnlocked: (Bool) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var working = false
    @State private var showPaywall = false
    @State private var message: String?

    var body: some View {
        let rewards = model.rewards
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Unlock day \(dayNumber)").font(Theme.display(30)).foregroundStyle(Theme.primaryText)
                        Text("Day 1 of every program is free. The other days come with Premium, or \(Rewards.sessionCost) credits unlock one day's session.")
                            .font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
                    }
                    HStack {
                        Text("Your credits").font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                        Spacer()
                        CreditDots(count: rewards.credits)
                    }
                    if rewards.credits >= Rewards.sessionCost {
                        Button("Use \(Rewards.sessionCost) credits") {
                            if rewards.spend(Rewards.sessionCost) { finish() }
                        }
                        .buttonStyle(PrimaryButtonStyle(tint: tint))
                    } else if model.ads.rewardedAvailable && rewards.adsLeftToday > 0 {
                        let needed = Rewards.sessionCost - rewards.credits
                        Button(working ? "Loading…" : "Watch a short video · \(needed) to go") { watch() }
                            .buttonStyle(PrimaryButtonStyle(tint: tint))
                            .disabled(working)
                    }
                    Button(model.store.trialEligible ? "Try Premium free for 7 days" : "Get Premium") { showPaywall = true }
                        .buttonStyle(GhostButtonStyle())
                    Button("Not now") { dismiss() }
                        .font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                    if let message {
                        Text(message).font(Theme.body(13)).foregroundStyle(Theme.warning)
                    }
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .sheet(isPresented: $showPaywall, onDismiss: {
            if model.hasPremiumAccess { finish() }
        }) {
            PaywallView().environment(model).preferredColorScheme(.dark)
        }
    }

    private func finish() {
        onUnlocked(true)
        dismiss()
    }

    private func watch() {
        working = true
        message = nil
        Task {
            let earned = await model.ads.showRewarded()
            working = false
            if earned {
                model.rewards.earnCredit()
                if model.rewards.credits >= Rewards.sessionCost, model.rewards.spend(Rewards.sessionCost) {
                    finish()
                }
            } else {
                message = "The video didn't finish, so nothing was unlocked. Try again or pick another option."
            }
        }
    }
}
