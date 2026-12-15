import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedMode: SessionMode?
    @State private var pendingStart: SessionConfiguration?
    @State private var showPaywall = HomeView.paywallOnLaunch
    @State private var showThanksOffer = false
    @AppStorage(Prefs.recommendedMode) private var recommendedMode = ""

    private static var paywallOnLaunch: Bool {
        #if DEBUG
        // Debug-only hook used by CI to screenshot the paywall.
        return ProcessInfo.processInfo.arguments.contains("-screenshotPaywall")
        #else
        return false
        #endif
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    NavigationLink { HistoryView() } label: { stats }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens your practice history")
                    QuickStartRow()
                    VStack(alignment: .leading, spacing: 14) {
                        SectionLabel(text: "Practices")
                        ForEach(SessionMode.allCases) { mode in
                            Button { selectedMode = mode } label: { ModeCard(mode: mode, recommended: mode.rawValue == recommendedMode) }
                                .buttonStyle(.plain)
                        }
                    }
                    NavigationLink { ProgramsView() } label: { ProgramsHomeRow() }
                        .buttonStyle(.plain)
                    if !model.store.isPremium {
                        if model.rewards.thanksOfferActive {
                            ThanksOfferCard { showThanksOffer = true }
                        }
                        premiumCard
                        if model.ads.rewardedAvailable { CreditsCard() }
                    }
                    AdSlot()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $selectedMode, onDismiss: startPendingSession) { mode in
            SessionSetupView(mode: mode) { config in
                pendingStart = config
            }
            .environment(model)
        }
        // Siri, Shortcuts, a widget or a link asked for a practice: open its setup.
        .onAppear { openPendingLaunch(); presentThanksOfferIfNew() }
        .onChange(of: model.pendingLaunch) { _, _ in openPendingLaunch() }
        .onChange(of: model.rewards.offerIntroPending) { _, _ in presentThanksOfferIfNew() }
        .sheet(isPresented: $showThanksOffer) {
            ThanksOfferView().environment(model).preferredColorScheme(.dark)
        }
    }

    /// Shows the thank-you offer once, right after it starts (after the ad has closed).
    private func presentThanksOfferIfNew() {
        guard model.rewards.offerIntroPending, model.rewards.thanksOfferActive,
              !model.store.isPremium, !model.session.isPresentingPlayer else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            guard model.rewards.offerIntroPending, selectedMode == nil, !showPaywall else { return }
            showThanksOffer = true
        }
    }

    private func openPendingLaunch() {
        guard let mode = model.pendingLaunch else { return }
        model.pendingLaunch = nil
        // A session already playing is never interrupted.
        guard !model.session.isPresentingPlayer else { return }
        selectedMode = mode
    }

    private var premiumCard: some View {
        Button { showPaywall = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Stillwave Premium").font(Theme.label(15)).foregroundStyle(Theme.primaryText)
                    Text(model.store.trialEligible ? "No ads and every voice. Try it free for 7 days." : "No ads and every voice. Pay once, or subscribe.")
                        .font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.tertiaryText)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.stroke)))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPaywall) {
            PaywallView().environment(model).preferredColorScheme(.dark)
        }
    }

    private func startPendingSession() {
        guard let config = pendingStart else { return }
        pendingStart = nil
        model.session.start(config)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(Theme.label(12))
                .foregroundStyle(Theme.tertiaryText)
                .textCase(.uppercase)
            Text(greeting)
                .font(Theme.display(36))
                .foregroundStyle(Theme.primaryText)
        }
        .padding(.top, 24)
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Rest well"
        }
    }

    private var stats: some View {
        let history = model.history
        return HStack(spacing: 12) {
            stat(value: "\(history.minutesThisWeek)", label: "min this week")
            stat(value: "\(history.streakDays)", label: history.streakDays == 1 ? "day streak" : "days streak")
            stat(value: "\(history.totalMinutes)", label: "min total")
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(Theme.numeric(28)).foregroundStyle(Theme.primaryText)
            Text(label).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
    }
}

struct ModeCard: View {
    let mode: SessionMode
    /// From the personal quiz: shows a small "Recommended for you" tag.
    var recommended: Bool = false

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: mode.gradient, center: UnitPoint(x: 0.35, y: 0.3),
                                         startRadius: 2, endRadius: 34))
                    .frame(width: 52, height: 52)
                    .shadow(color: mode.tint.opacity(0.45), radius: 14)
                Image(systemName: mode.symbol)
                    .font(.system(size: 19, weight: .light))
                    .foregroundStyle(.white.opacity(0.92))
            }
            VStack(alignment: .leading, spacing: 4) {
                if recommended {
                    Text("Recommended for you")
                        .font(Theme.label(10))
                        .tracking(0.6)
                        .foregroundStyle(Theme.accent)
                        .textCase(.uppercase)
                }
                Text(mode.title).font(Theme.title(20)).foregroundStyle(Theme.primaryText)
                Text(mode.subtitle).font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 8)
            Text("\(SessionConfiguration.load(for: mode).minutes) min")
                .font(Theme.label(12))
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [mode.tint.opacity(0.16), Theme.surface],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(recommended ? mode.tint.opacity(0.7) : Theme.stroke, lineWidth: recommended ? 1 : 0.5))
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens session setup")
    }
}
