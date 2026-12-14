import StoreKit
import UIKit

extension Store {
    /// Opens Apple's own manage/cancel screen for this app's subscriptions, right inside the
    /// app. Falls back to the App Store's subscriptions page if the sheet can't be shown.
    func showManageSubscriptions() async {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene: UIWindowScene? = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        if let scene {
            do {
                try await AppStore.showManageSubscriptions(in: scene)
                // Cancelling changes renewal info without a new transaction, so check again.
                await refreshEntitlements()
                return
            } catch {
                // Fall through to the App Store page.
            }
        }
        if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }
}
