import Foundation
import Observation
import StoreKit

/// Stillwave Premium via StoreKit 2: a lifetime unlock (non-consumable) or a subscription
/// (annual or monthly, both with a 7-day free trial). Premium removes ads and unlocks premium voices.
///
/// Purchases go through Apple only; the app receives just a signed entitlement. The last
/// known state is cached so Premium works offline.
@MainActor
@Observable
final class Store {
    static let lifetimeID = "stillwave.lifetime"
    static let annualID = "stillwave.premium.annual"
    static let monthlyID = "stillwave.premium.monthly"
    /// Cheaper "thank-you" versions, shown only to free users who watch a lot of ads
    /// (see Rewards.offerAfterVideos). Same benefits; separate products so no server is needed.
    static let thanksAnnualID = "stillwave.premium.annual.thanks"
    static let thanksLifetimeID = "stillwave.lifetime.thanks"
    static let productIDs = [lifetimeID, annualID, monthlyID, thanksAnnualID, thanksLifetimeID]
    static let subscriptionIDs = [annualID, monthlyID, thanksAnnualID]

    /// UserDefaults key that the rest of the app (e.g. SessionController) can read.
    static let premiumCacheKey = "premiumActive"
    static let ownerUnlockKey = "ownerUnlock"

    private(set) var products: [Product] = []
    private(set) var isPremium: Bool = UserDefaults.standard.bool(forKey: Store.premiumCacheKey)
    private(set) var isLoading = false
    private(set) var lastError: String?
    /// Apple gives each Apple ID one free trial per subscription group. Assume eligible
    /// until StoreKit says otherwise, so the offer isn't hidden while offline.
    private(set) var trialEligible = true
    /// The subscription this Apple ID currently has, if any (not set for Lifetime alone).
    private(set) var activeSubscriptionID: String?
    /// When the current free trial ends, while one is running.
    private(set) var trialEndsAt: Date?
    /// False once the person has turned off auto-renew during the trial.
    private(set) var trialWillRenew = true

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refreshEntitlements()
            }
        }
        Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlements()
        }
    }

    func product(_ id: String) -> Product? { products.first { $0.id == id } }

    /// True when this product's free trial can be shown to this Apple ID. With no prices
    /// loaded, falls back to the configured offer (both subscriptions have one).
    func hasFreeTrial(_ id: String) -> Bool {
        guard id != Self.lifetimeID, trialEligible else { return false }
        guard let product = product(id) else { return true }
        return product.subscription?.introductoryOffer?.paymentMode == .freeTrial
    }

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await Product.products(for: Self.productIDs)
            products = Self.productIDs.compactMap { id in loaded.first { $0.id == id } }
            if let subscription = products.first(where: { $0.id == Self.annualID })?.subscription {
                trialEligible = await subscription.isEligibleForIntroOffer
            }
        } catch {
            lastError = "Prices couldn't be loaded. Check your connection and try again."
        }
    }

    func refreshEntitlements() async {
        var premium = false
        var subscriptionID: String? = nil
        var trialTransaction: Transaction? = nil
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               Self.productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                premium = true
                if Self.subscriptionIDs.contains(transaction.productID) {
                    subscriptionID = transaction.productID
                    if isFreeTrial(transaction) { trialTransaction = transaction }
                }
            }
        }
        activeSubscriptionID = subscriptionID
        await updateTrial(trialTransaction, askPermission: false)
        #if DEBUG
        // Personal Xcode installs can't buy from the App Store; the owner can unlock in Settings.
        if UserDefaults.standard.bool(forKey: Self.ownerUnlockKey) { premium = true }
        #endif
        isPremium = premium
        UserDefaults.standard.set(premium, forKey: Self.premiumCacheKey)
    }

    /// Returns true when the purchase completed and Premium is active.
    func purchase(_ product: Product) async -> Bool {
        lastError = nil
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    lastError = "The purchase couldn't be verified."
                    return false
                }
                await transaction.finish()
                if Self.subscriptionIDs.contains(transaction.productID), isFreeTrial(transaction),
                   let trialEnd = transaction.expirationDate {
                    // The one moment we ask for notification permission: a trial just started.
                    await TrialReminder.schedule(trialEnd: trialEnd, askPermission: true)
                }
                await refreshEntitlements()
                return isPremium
            case .pending:
                lastError = "Your purchase is waiting for approval."
                return false
            case .userCancelled:
                return false
            @unknown default:
                return false
            }
        } catch {
            lastError = "The purchase didn't go through. Please try again."
            return false
        }
    }

    func restore() async {
        lastError = nil
        do {
            try await AppStore.sync()
        } catch {
            lastError = "Couldn't reach the App Store to restore purchases."
        }
        await refreshEntitlements()
        if !isPremium && lastError == nil { lastError = "No previous purchase was found for this Apple ID." }
    }

    // MARK: Free trial

    /// True for a subscription transaction that is still inside its free introductory offer.
    private func isFreeTrial(_ transaction: Transaction) -> Bool {
        guard transaction.offerType == .introductory else { return false }
        if let expiry = transaction.expirationDate, expiry <= Date() { return false }
        if let offer = product(transaction.productID)?.subscription?.introductoryOffer {
            return offer.paymentMode == .freeTrial
        }
        // Prices not loaded (offline): both subscriptions are configured with a free trial.
        return true
    }

    /// Keeps `trialEndsAt` and the trial reminder in step with the current trial, if any.
    /// No trial (cancelled, expired or converted to paid) removes the reminder.
    private func updateTrial(_ transaction: Transaction?, askPermission: Bool) async {
        guard let transaction, let trialEnd = transaction.expirationDate else {
            trialEndsAt = nil
            trialWillRenew = true
            TrialReminder.cancel()
            return
        }
        trialEndsAt = trialEnd
        let renews: Bool? = await willAutoRenew(transaction)
        trialWillRenew = renews ?? true
        if renews == false {
            // Already cancelled: it simply ends, so there's nothing to remind about.
            TrialReminder.cancel()
        } else {
            await TrialReminder.schedule(trialEnd: trialEnd, askPermission: askPermission)
        }
    }

    /// Whether the subscription behind `transaction` is set to renew, or nil if unknown (offline).
    private func willAutoRenew(_ transaction: Transaction) async -> Bool? {
        guard let subscription = product(transaction.productID)?.subscription else { return nil }
        guard let statuses = try? await subscription.status else { return nil }
        for status in statuses {
            guard case .verified(let statusTransaction) = status.transaction,
                  statusTransaction.originalID == transaction.originalID,
                  case .verified(let info) = status.renewalInfo else { continue }
            return info.willAutoRenew
        }
        return nil
    }

    #if DEBUG
    func setOwnerUnlock(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.ownerUnlockKey)
        Task { await refreshEntitlements() }
    }
    #endif
}
