import StoreKit
import SwiftUI

/// A time-limited, cheaper Premium for free users who have watched a lot of reward videos
/// (Rewards.offerAfterVideos). Everything is decided on the device: no account, no server.
struct ThanksOfferView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Store.thanksAnnualID
    @State private var working = false

    var body: some View {
        let store = model.store
        let rewards = model.rewards
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Theme.accent)
                        Text("A thank-you price")
                            .font(Theme.display(32))
                            .foregroundStyle(Theme.primaryText)
                        Text("You've watched \(rewards.videosWatched) videos to support Stillwave. Thank you. For a short time, Premium costs less for you: no ads, every voice, any length.")
                            .font(Theme.body(15))
                            .foregroundStyle(Theme.secondaryText)
                        if let expiry = rewards.offerExpiry, rewards.thanksOfferActive {
                            (Text("Ends in ") + Text(expiry, style: .relative))
                                .font(Theme.label(13))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.top, 8)

                    VStack(spacing: 10) {
                        option(Store.thanksAnnualID, title: "Yearly",
                               price: price(Store.thanksAnnualID, fallback: "$24.99") + " / year",
                               was: price(Store.annualID, fallback: "$39.99"),
                               detail: "Stays at this price every year you keep it. Cancel anytime.")
                        option(Store.thanksLifetimeID, title: "Lifetime",
                               price: price(Store.thanksLifetimeID, fallback: "$49.99"),
                               was: price(Store.lifetimeID, fallback: "$69.99"),
                               detail: "One payment. Yours forever. Family Sharing included.")
                    }

                    Button(working ? "Working…" : (selected == Store.thanksLifetimeID ? "Unlock forever" : "Subscribe")) { buy() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(working || store.product(selected) == nil || !rewards.thanksOfferActive)
                        .opacity(store.product(selected) == nil ? 0.5 : 1)
                    if let error = store.lastError {
                        Text(error).font(Theme.body(12)).foregroundStyle(Theme.warning)
                    } else if store.products.isEmpty && !store.isLoading {
                        Text("Prices aren't available right now. Purchases need an internet connection and the App Store.")
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }

                    Text("The yearly plan renews automatically at the price shown unless cancelled at least 24 hours before the end of the year. Your Apple ID is charged at confirmation. Manage or cancel in Settings › Apple ID › Subscriptions. Lifetime is a one-time purchase.")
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
        }
        .task { if store.products.isEmpty { await store.loadProducts() } }
        .onAppear { rewards.markThanksOfferIntroShown() }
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

    private func option(_ id: String, title: String, price: String, was: String, detail: String) -> some View {
        let isSelected = selected == id
        return Button { selected = id } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.tertiaryText)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(title).font(Theme.label(16)).foregroundStyle(Theme.primaryText)
                        Spacer()
                        Text(was).font(Theme.body(13)).strikethrough().foregroundStyle(Theme.tertiaryText)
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

/// Compact Home card while the thank-you offer is running.
struct ThanksOfferCard: View {
    @Environment(AppModel.self) private var model
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your thank-you price").font(Theme.label(15)).foregroundStyle(Theme.primaryText)
                    if let expiry = model.rewards.offerExpiry {
                        (Text("Premium for less. Ends in ") + Text(expiry, style: .relative))
                            .font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.tertiaryText)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.accent.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.accent.opacity(0.5))))
        }
        .buttonStyle(.plain)
    }
}
