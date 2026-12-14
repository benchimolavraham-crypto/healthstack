import SwiftUI
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// Where ads may appear for free users. Ads are never shown during a session, never play
/// sound, and never appear for Premium users.
///
/// The Google Mobile Ads SDK is not linked yet. Ads switch on only when:
///  1. the GoogleMobileAds Swift package is added to the project, and
///  2. Info.plist has `GADApplicationIdentifier` (your AdMob app ID) and `StillwaveAdUnitID`.
/// Until then this view renders nothing, so the app stays free of third-party code.
/// Before enabling ads, update legal/PRIVACY.md (ad SDKs collect device data) and the
/// App Store privacy label, and add Google's consent form (UMP) for the EEA/UK.
struct AdSlot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.store.isPremium, AdsConfiguration.isEnabled {
            BannerAd()
                .frame(height: 50)
                .frame(maxWidth: .infinity)
        }
    }
}

enum AdsConfiguration {
    static var adUnitID: String? {
        Bundle.main.object(forInfoDictionaryKey: "StillwaveAdUnitID") as? String
    }

    static var isEnabled: Bool {
        #if canImport(GoogleMobileAds)
        return Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") != nil && adUnitID != nil
        #else
        return false
        #endif
    }
}

#if canImport(GoogleMobileAds)
private struct BannerAd: UIViewRepresentable {
    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = AdsConfiguration.adUnitID
        banner.rootViewController = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        // Non-personalised ads: no tracking prompt needed.
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)
        banner.load(request)
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}
}
#else
private struct BannerAd: View {
    var body: some View { EmptyView() }
}
#endif
