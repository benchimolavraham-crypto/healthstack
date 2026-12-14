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
    static let productIDs = [lifetimeID, annualID, monthlyID]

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
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               Self.productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                premium = true
            }
        }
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

    #if DEBUG
    func setOwnerUnlock(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.ownerUnlockKey)
        Task { await refreshEntitlements() }
    }
    #endif
}
