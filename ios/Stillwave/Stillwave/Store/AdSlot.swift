import SwiftUI
import UIKit
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// Ads for free users. Three kinds, all kept away from the practice itself:
///  * a banner on the Home screen and the session summary;
///  * opt-in rewarded videos that earn credits (see `Rewards`);
///  * an occasional muted ad between sessions: at most one every three finished sessions,
///    never after Sleep, and only once the summary is closed.
/// Ads never show during a session or to Premium or day-pass users.
///
/// The Google Mobile Ads Swift package is linked. The AdMob IDs come from build settings
/// (STILLWAVE_ADMOB_APP_ID, _BANNER, _REWARDED, _INTERSTITIAL) through Info.plist. They are
/// Google's public TEST IDs for now, which show "Test Ad" placeholders and earn nothing;
/// replace them with your own AdMob IDs before release. Each ad kind switches off when its
/// ID is empty. If the package is ever removed, Debug builds fall back to a 5-second
/// test ad so the credit system can still be tried.
/// Before enabling ads, update legal/PRIVACY.md (ad SDKs collect device data) and the
/// App Store privacy label, and add Google's consent form (UMP) for the EEA/UK.
struct AdSlot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.hasPremiumAccess, AdsConfiguration.bannerEnabled {
            BannerAd()
                .frame(height: 50)
                .frame(maxWidth: .infinity)
        }
    }
}

enum AdsConfiguration {
    private static func string(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty, !value.hasPrefix("$(") else { return nil }
        return value
    }

    static var bannerUnitID: String? { string("StillwaveAdUnitID") }
    static var rewardedUnitID: String? { string("StillwaveRewardedUnitID") }
    static var interstitialUnitID: String? { string("StillwaveInterstitialUnitID") }

    static var sdkEnabled: Bool {
        #if canImport(GoogleMobileAds)
        return string("GADApplicationIdentifier") != nil
        #else
        return false
        #endif
    }

    static var bannerEnabled: Bool { sdkEnabled && bannerUnitID != nil }
    static var rewardedEnabled: Bool { sdkEnabled && rewardedUnitID != nil }
    static var interstitialEnabled: Bool { sdkEnabled && interstitialUnitID != nil }

    #if canImport(GoogleMobileAds)
    /// Non-personalised ads only: no tracking prompt, no ad profile.
    static func request() -> Request {
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)
        return request
    }
    #endif

    @MainActor
    static func topViewController() -> UIViewController? {
        var controller = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let presented = controller?.presentedViewController { controller = presented }
        return controller
    }
}

/// Full-screen ads: rewarded videos and the occasional between-sessions ad.
@MainActor
@Observable
final class FullScreenAds {
    private(set) var isShowing = false

    /// True when the "watch an ad" option should be offered.
    var rewardedAvailable: Bool {
        #if DEBUG && !canImport(GoogleMobileAds)
        return true
        #else
        return AdsConfiguration.rewardedEnabled
        #endif
    }

    #if canImport(GoogleMobileAds)
    @ObservationIgnored private var rewarded: RewardedAd?
    @ObservationIgnored private var interstitial: InterstitialAd?
    @ObservationIgnored private let delegate = FullScreenDelegate()
    #endif

    init() {
        #if canImport(GoogleMobileAds)
        guard AdsConfiguration.sdkEnabled else { return }
        MobileAds.shared.start(completionHandler: nil)
        Task { await preload() }
        #endif
    }

    /// Shows a rewarded video. Returns true only if the viewer earned the reward.
    func showRewarded() async -> Bool {
        guard !isShowing else { return false }
        isShowing = true
        defer { isShowing = false }
        #if canImport(GoogleMobileAds)
        guard AdsConfiguration.rewardedEnabled, let unit = AdsConfiguration.rewardedUnitID else { return false }
        if rewarded == nil { rewarded = try? await RewardedAd.load(with: unit, request: AdsConfiguration.request()) }
        guard let ad = rewarded, let root = AdsConfiguration.topViewController() else { return false }
        rewarded = nil
        MobileAds.shared.isApplicationMuted = false
        ad.fullScreenContentDelegate = delegate
        var earned = false
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            delegate.onDismiss = { done.resume() }
            ad.present(from: root) { earned = true }
        }
        Task { await preload() }
        return earned
        #elseif DEBUG
        // No SDK: a 5-second test ad stands in, so the credit system can be tried.
        guard let root = AdsConfiguration.topViewController() else { return false }
        return await withCheckedContinuation { continuation in
            let host = UIHostingController(rootView: TestAdView { earned in
                root.dismiss(animated: true) { continuation.resume(returning: earned) }
            })
            host.modalPresentationStyle = .fullScreen
            host.overrideUserInterfaceStyle = .dark
            root.present(host, animated: true)
        }
        #else
        return false
        #endif
    }

    /// Shows a muted between-sessions ad if one is ready. Never blocks; never retries.
    func showInterstitialIfReady() {
        #if canImport(GoogleMobileAds)
        guard !isShowing, let ad = interstitial, let root = AdsConfiguration.topViewController() else { return }
        interstitial = nil
        MobileAds.shared.isApplicationMuted = true
        ad.present(from: root)
        Task { await preload() }
        #endif
    }

    #if canImport(GoogleMobileAds)
    private func preload() async {
        if rewarded == nil, let unit = AdsConfiguration.rewardedUnitID {
            rewarded = try? await RewardedAd.load(with: unit, request: AdsConfiguration.request())
        }
        if interstitial == nil, let unit = AdsConfiguration.interstitialUnitID {
            interstitial = try? await InterstitialAd.load(with: unit, request: AdsConfiguration.request())
        }
    }
    #endif
}

#if canImport(GoogleMobileAds)
private final class FullScreenDelegate: NSObject, FullScreenContentDelegate {
    var onDismiss: (() -> Void)?

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { fire() }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { fire() }

    private func fire() {
        let callback = onDismiss
        onDismiss = nil
        callback?()
    }
}

private struct BannerAd: UIViewRepresentable {
    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = AdsConfiguration.bannerUnitID
        banner.rootViewController = AdsConfiguration.topViewController()
        banner.load(AdsConfiguration.request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}
}
#else
private struct BannerAd: View {
    var body: some View { EmptyView() }
}
#endif

/// Debug-only stand-in for a rewarded video: 5 seconds, then the reward.
struct TestAdView: View {
    let onFinish: (Bool) -> Void
    @State private var remaining = 5

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("Test ad").font(Theme.display(30)).foregroundStyle(Theme.primaryText)
            Text("A real video ad plays here once Google AdMob is set up.")
                .font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Text(remaining > 0 ? "Reward in \(remaining)…" : "Reward earned")
                .font(Theme.label(15)).foregroundStyle(Theme.accent)
            Spacer()
            Button(remaining > 0 ? "Close without reward" : "Collect credit") { onFinish(remaining == 0) }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(28)
        .background(Theme.background.ignoresSafeArea())
        .task {
            while remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                remaining -= 1
            }
        }
    }
}
