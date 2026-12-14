import StoreKit
import SwiftUI

struct PaywallView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Store.annualID
    @State private var working = false
    @State private var legal: LegalPage?
    @State private var showHardship = false

    private enum LegalPage: String, Identifiable {
        case terms, privacy
        var id: String { rawValue }
    }

    var body: some View {
        let store = model.store
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Stillwave Premium")
                            .font(Theme.display(34))
                            .foregroundStyle(Theme.primaryText)
                        Text(store.trialEligible
                             ? "Try everything free for 7 days. Cancel anytime before it ends and you pay nothing."
                             : "Pay once and keep it forever, or subscribe.")
                            .font(Theme.body(15))
                            .foregroundStyle(Theme.secondaryText)
                        if let trialEnd = store.trialEndsAt {
                            Text(trialLine(trialEnd, renews: store.trialWillRenew))
                                .font(Theme.label(13))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 10) {
                        perk("nosign", "No ads, ever")
                        perk("waveform", "Every guide voice, including premium natural voices")
                        perk("moon.stars", "Sessions of any length, up to 3 hours")
                        perk("star", "Save as many favorite mixes as you like")
                        perk("lock.shield", "Still private: no account, nothing leaves your iPhone")
                        perk("person.3", "Family Sharing: share with up to 5 family members")
                        perk("heart", "Supports an independent app")
                    }

                    VStack(spacing: 10) {
                        option(Store.annualID, title: "Yearly",
                               badge: store.hasFreeTrial(Store.annualID) ? "7 days free" : "Most popular",
                               price: price(Store.annualID, fallback: "$39.99") + " / year",
                               detail: store.hasFreeTrial(Store.annualID)
                                   ? "Free for 7 days, then billed yearly. Cancel anytime."
                                   : "Billed yearly. Cancel anytime.")
                        option(Store.monthlyID, title: "Monthly",
                               badge: store.hasFreeTrial(Store.monthlyID) ? "7 days free" : nil,
                               price: price(Store.monthlyID, fallback: "$7.99") + " / month",
                               detail: store.hasFreeTrial(Store.monthlyID)
                                   ? "Free for 7 days, then billed monthly. Cancel anytime."
                                   : "Billed monthly. Cancel anytime.")
                        option(Store.lifetimeID, title: "Lifetime", badge: "Best value",
                               price: price(Store.lifetimeID, fallback: "$69.99"),
                               detail: "One payment. Yours forever. Family Sharing included.")
                    }

                    if selected == Store.lifetimeID && store.trialEligible {
                        Text("Apple doesn't allow free trials on one-time purchases. To try first, start a free trial on Yearly or Monthly; you can switch to Lifetime any time and cancel the subscription in Settings › Apple ID › Subscriptions.")
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }

                    billingNote

                    if let error = store.lastError {
                        Text(error).font(Theme.body(13)).foregroundStyle(Theme.warning)
                    }

                    Button(buttonTitle) { buy() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(working || store.product(selected) == nil)
                        .opacity(store.product(selected) == nil ? 0.5 : 1)
                    if store.products.isEmpty && !store.isLoading {
                        Text("Prices aren't available right now. Purchases need an internet connection and the App Store.")
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }

                    HStack(spacing: 18) {
                        Button("Restore purchases") { Task { working = true; await store.restore(); working = false; if store.isPremium { dismiss() } } }
                        Button("Terms") { legal = .terms }
                        Button("Privacy") { legal = .privacy }
                    }
                    .font(Theme.label(13))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)

                    Button("Can't afford Premium?") { showHardship = true }
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity)

                    Text("Subscriptions renew automatically at the price shown unless cancelled at least 24 hours before the end of the current period. Your Apple ID is charged at confirmation of purchase, or when the free trial ends. Manage or cancel in Settings › Apple ID › Subscriptions. Lifetime is a one-time purchase.")
                        .font(Theme.body(11))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { dismiss() }.foregroundStyle(Theme.secondaryText)
                }
            }
            .sheet(item: $legal) { page in
                NavigationStack {
                    LegalDocumentView(title: page == .terms ? "Terms of Use" : "Privacy Policy",
                                      markdown: page == .terms ? LegalText.terms : LegalText.privacy)
                }
                .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showHardship) {
                HardshipView().preferredColorScheme(.dark)
            }
        }
        .task { if store.products.isEmpty { await store.loadProducts() } }
    }

    /// Plain-language billing summary: trial length, price after, and how to cancel.
    private var billingNote: some View {
        let store = model.store
        let yearly = price(Store.annualID, fallback: "$39.99")
        let monthly = price(Store.monthlyID, fallback: "$7.99")
        var lines: [String] = []
        if store.trialEligible {
            lines.append("Yearly and Monthly start with a 7-day free trial. Nothing is charged during the trial.")
            lines.append("When the trial ends, Apple charges \(yearly) a year or \(monthly) a month, renewing until you cancel.")
            lines.append("If you allow notifications, we'll remind you 2 days before the trial ends.")
            lines.append("Cancel at least 24 hours before the trial ends and you won't be charged.")
        } else {
            lines.append("Yearly is \(yearly) a year and Monthly is \(monthly) a month, renewing until you cancel.")
        }
        lines.append("Cancel anytime in Stillwave › Settings › Manage or cancel subscription, or in iOS Settings › Apple ID › Subscriptions.")
        lines.append("Lifetime is one payment, with no renewals.")
        return VStack(alignment: .leading, spacing: 8) {
            Text("How billing works").font(Theme.label(14)).foregroundStyle(Theme.primaryText)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Text("•").foregroundStyle(Theme.tertiaryText)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
                .font(Theme.body(13))
                .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
    }

    private func trialLine(_ end: Date, renews: Bool) -> String {
        let when: String = end.formatted(date: .abbreviated, time: .shortened)
        return renews ? "Your free trial ends \(when)." : "Your free trial ends \(when) and won't renew."
    }

    private var buttonTitle: String {
        if working { return "Working…" }
        switch selected {
        case Store.lifetimeID: return "Unlock forever"
        default: return model.store.hasFreeTrial(selected) ? "Start 7-day free trial" : "Subscribe"
        }
    }

    private func price(_ id: String, fallback: String) -> String {
        model.store.product(id)?.displayPrice ?? fallback
    }

    private func buy() {
        guard let product = model.store.product(selected) else { return }
        working = true
        Task {
            let ok = await model.store.purchase(product)
            working = false
            if ok { dismiss() }
        }
    }

    private func perk(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 22)
            Text(text).font(Theme.body(15)).foregroundStyle(Theme.primaryText)
        }
    }

    private func option(_ id: String, title: String, badge: String?, price: String, detail: String) -> some View {
        let isSelected = selected == id
        return Button { selected = id } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.tertiaryText)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(title).font(Theme.label(16)).foregroundStyle(Theme.primaryText)
                        if let badge {
                            Text(badge)
                                .font(Theme.label(10))
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.accent.opacity(0.2)))
                                .foregroundStyle(Theme.accent)
                        }
                        Spacer()
                        Text(price).font(Theme.label(15)).foregroundStyle(Theme.primaryText)
                    }
                    Text(detail).font(Theme.body(12)).foregroundStyle(Theme.secondaryText)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? Theme.accent.opacity(0.10) : Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(isSelected ? Theme.accent.opacity(0.6) : Theme.stroke))
            )
        }
        .buttonStyle(.plain)
    }
}
