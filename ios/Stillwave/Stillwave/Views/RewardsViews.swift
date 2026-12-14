import SwiftUI

/// Home-screen card for free users: credit balance, "watch an ad" and the day pass.
struct CreditsCard: View {
    @Environment(AppModel.self) private var model
    @State private var working = false

    var body: some View {
        let rewards = model.rewards
        Card {
            HStack {
                SectionLabel(text: "Free Premium for a day")
                Spacer()
                CreditDots(count: rewards.credits)
            }
            if rewards.passActive, let expiry = rewards.passExpiry {
                Label("Day pass active until \(expiry.formatted(date: .omitted, time: .shortened))",
                      systemImage: "sparkles")
                    .font(Theme.body(14)).foregroundStyle(Theme.accent)
            }
            Text("Watch a short video to earn a credit. One credit unlocks a full Premium session: any length, any voice. \(Rewards.passCost) credits unlock everything, with no ads, for \(Rewards.passHours) hours.")
                .font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 10) {
                if model.ads.rewardedAvailable {
                    Button(earnTitle) { earn() }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(working || !rewards.canEarn)
                        .opacity(rewards.canEarn ? 1 : 0.5)
                }
                Button(rewards.passActive ? "Add 24 h" : "Day pass · \(Rewards.passCost)") {
                    rewards.redeemPass()
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(rewards.credits < Rewards.passCost)
                .opacity(rewards.credits < Rewards.passCost ? 0.5 : 1)
            }
            if model.ads.rewardedAvailable && rewards.adsLeftToday == 0 {
                Text("That's all the videos for today. More tomorrow.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private var earnTitle: String {
        if working { return "Loading…" }
        if model.rewards.credits >= Rewards.maxCredits { return "Credits full" }
        return "Watch video · +1"
    }

    private func earn() {
        working = true
        Task {
            if await model.ads.showRewarded() { model.rewards.earnCredit() }
            working = false
        }
    }
}

/// Shown when a free user picks a session longer than the free limit, or a Premium voice.
/// One credit unlocks the whole session: any length and any voice.
struct LongSessionUnlockView: View {
    /// Set when the session is longer than the free limit.
    let minutes: Int?
    /// Set when the chosen guide is a Premium voice.
    let voiceName: String?
    let tint: Color
    /// Called with true when the session was unlocked, false to shorten it to the free limit.
    let onChoice: (Bool) -> Void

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
                        Text("Unlock this session").font(Theme.display(30)).foregroundStyle(Theme.primaryText)
                        Text(reason).font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
                    }
                    HStack {
                        Text("Your credits").font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                        Spacer()
                        CreditDots(count: rewards.credits)
                    }

                    if rewards.credits > 0 {
                        Button("Use 1 credit") {
                            if rewards.spend(1) { choose(true) }
                        }
                        .buttonStyle(PrimaryButtonStyle(tint: tint))
                    }
                    if model.ads.rewardedAvailable && rewards.adsLeftToday > 0 {
                        Button(working ? "Loading…" : "Watch a short video to unlock") { watch() }
                            .buttonStyle(rewards.credits > 0 ? AnyButtonStyle(GhostButtonStyle()) : AnyButtonStyle(PrimaryButtonStyle(tint: tint)))
                            .disabled(working)
                    }
                    Button(model.store.trialEligible ? "Try Premium free for 7 days" : "Get Premium") { showPaywall = true }
                        .buttonStyle(GhostButtonStyle())
                    Button(freeTitle) { choose(false) }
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
            if model.hasPremiumAccess { choose(true) }
        }) {
            PaywallView().environment(model).preferredColorScheme(.dark)
        }
    }

    private var reason: String {
        switch (minutes, voiceName) {
        case let (m?, v?):
            return "This \(m)-minute session with \(v) uses Premium: free sessions are up to \(Rewards.freeMinuteLimit) minutes with a free voice. One credit unlocks it."
        case let (m?, nil):
            return "Free sessions are up to \(Rewards.freeMinuteLimit) minutes. One credit unlocks this \(m)-minute session."
        case let (nil, v?):
            return "\(v) is a Premium voice. One credit lets you hear \(v) for this whole session."
        default:
            return "One credit unlocks this session."
        }
    }

    private var freeTitle: String {
        switch (minutes, voiceName) {
        case (_?, _?): return "Do \(Rewards.freeMinuteLimit) minutes with a free voice"
        case (_?, nil): return "Do \(Rewards.freeMinuteLimit) minutes instead"
        default: return "Use a free voice this time"
        }
    }

    private func choose(_ unlocked: Bool) {
        onChoice(unlocked)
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
                if model.rewards.spend(1) { choose(true) }
            } else {
                message = "The video didn't finish, so nothing was unlocked. Try again or pick another option."
            }
        }
    }
}

/// Small row of dots showing the credit balance.
struct CreditDots: View {
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(Rewards.maxCredits, max(count, Rewards.passCost)), id: \.self) { i in
                Circle()
                    .fill(i < count ? Theme.accent : Theme.surfaceStrong)
                    .frame(width: 7, height: 7)
            }
            Text("\(count)").font(Theme.label(12)).foregroundStyle(Theme.secondaryText).padding(.leading, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) credits")
    }
}

/// Lets a button pick its style at runtime.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: ButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
