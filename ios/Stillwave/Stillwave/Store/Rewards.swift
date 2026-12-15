import Foundation
import Observation

/// The free tier's "watch an ad, earn a credit" system.
///
/// * Free users get sessions up to `freeMinuteLimit` minutes, the free voices and every
///   sound and mode. Safety features are never locked.
/// * Watching an optional rewarded ad earns one credit (at most `dailyAdLimit` a day).
/// * `sessionCost` credits unlock one Premium session (any length, any voice).
///   `passCost` credits buy a 24-hour Premium pass: no ads, every voice, any length.
/// * Each video earns roughly 1.5–2 US cents, so these costs are set so that ads are a
///   real alternative for people who won't pay, not a cheaper Premium.
///
/// Credits can't be bought; they're only earned by watching ads (App Store Guideline 3.1.1
/// requires paid unlocks to go through In-App Purchase, which Premium does).
/// Everything is stored on the device.
@MainActor
@Observable
final class Rewards {
    static let freeMinuteLimit = 30
    static let dailyAdLimit = 30
    static let maxCredits = 40
    static let sessionCost = 3
    static let passCost = 20
    static let passHours = 24
    /// New users start with enough credits to try one Premium session.
    static let welcomeCredits = 3
    /// After this many videos, a free user gets a time-limited thank-you price on Premium.
    static let offerAfterVideos = 30
    static let offerHours = 72
    /// The offer can come back at most once a month, after another `offerAfterVideos` videos.
    static let offerCooldownDays = 30

    private enum Key {
        static let credits = "rewardCredits"
        static let started = "rewardStarted"
        static let adsDay = "rewardAdsDay"
        static let adsToday = "rewardAdsToday"
        static let passExpiry = "rewardPassExpiry"
        static let sessionsSinceInterstitial = "sessionsSinceInterstitial"
        static let videosWatched = "rewardVideosWatched"
        static let videosAtLastOffer = "rewardVideosAtLastOffer"
        static let offerExpiry = "thanksOfferExpiry"
        static let offerNextAllowed = "thanksOfferNextAllowed"
        static let offerIntroPending = "thanksOfferIntroPending"
    }

    private let defaults = UserDefaults.standard
    private(set) var credits: Int
    private var adsCount: Int
    private var adsDay: String
    private(set) var passExpiry: Date?
    /// Every rewarded video this person has finished, on this device. Never leaves the device.
    private(set) var videosWatched: Int
    private(set) var offerExpiry: Date?
    /// True until the thank-you offer has been presented once.
    private(set) var offerIntroPending: Bool

    init() {
        if !defaults.bool(forKey: Key.started) {
            defaults.set(true, forKey: Key.started)
            defaults.set(Self.welcomeCredits, forKey: Key.credits)
        }
        credits = defaults.integer(forKey: Key.credits)
        passExpiry = defaults.object(forKey: Key.passExpiry) as? Date
        adsDay = defaults.string(forKey: Key.adsDay) ?? ""
        adsCount = defaults.integer(forKey: Key.adsToday)
        videosWatched = defaults.integer(forKey: Key.videosWatched)
        offerExpiry = defaults.object(forKey: Key.offerExpiry) as? Date
        offerIntroPending = defaults.bool(forKey: Key.offerIntroPending)
    }

    // MARK: Status

    var passActive: Bool { (passExpiry ?? .distantPast) > Date() }

    /// Ads watched today (resets at local midnight).
    var adsToday: Int { adsDay == Self.today ? adsCount : 0 }

    var adsLeftToday: Int { max(0, Self.dailyAdLimit - adsToday) }

    var canEarn: Bool { adsLeftToday > 0 && credits < Self.maxCredits }

    /// Read from anywhere (including the audio side) without touching the main actor.
    nonisolated static func passActiveNow() -> Bool {
        ((UserDefaults.standard.object(forKey: Key.passExpiry) as? Date) ?? .distantPast) > Date()
    }

    // MARK: Earning and spending

    /// Call only after the ad network confirms the reward.
    func earnCredit() {
        adsCount = adsToday + 1
        adsDay = Self.today
        credits = min(Self.maxCredits, credits + 1)
        defaults.set(adsDay, forKey: Key.adsDay)
        defaults.set(adsCount, forKey: Key.adsToday)
        defaults.set(credits, forKey: Key.credits)
        videosWatched += 1
        defaults.set(videosWatched, forKey: Key.videosWatched)
        checkThanksOffer()
    }

    // MARK: Thank-you offer

    var thanksOfferActive: Bool { (offerExpiry ?? .distantPast) > Date() }

    /// Starts a \(offerHours)-hour offer once someone has watched enough videos since the last one,
    /// and no more than once every `offerCooldownDays` days.
    private func checkThanksOffer() {
        guard !thanksOfferActive else { return }
        let since = videosWatched - defaults.integer(forKey: Key.videosAtLastOffer)
        let nextAllowed = (defaults.object(forKey: Key.offerNextAllowed) as? Date) ?? .distantPast
        guard since >= Self.offerAfterVideos, Date() >= nextAllowed else { return }
        let now = Date()
        let expiry = now.addingTimeInterval(TimeInterval(Self.offerHours) * 3600)
        offerExpiry = expiry
        offerIntroPending = true
        defaults.set(expiry, forKey: Key.offerExpiry)
        defaults.set(true, forKey: Key.offerIntroPending)
        defaults.set(videosWatched, forKey: Key.videosAtLastOffer)
        defaults.set(now.addingTimeInterval(TimeInterval(Self.offerCooldownDays) * 86_400), forKey: Key.offerNextAllowed)
    }

    func markThanksOfferIntroShown() {
        offerIntroPending = false
        defaults.set(false, forKey: Key.offerIntroPending)
    }

    @discardableResult
    func spend(_ amount: Int) -> Bool {
        guard credits >= amount else { return false }
        credits -= amount
        defaults.set(credits, forKey: Key.credits)
        return true
    }

    /// Spends `passCost` credits on 24 hours of Premium. An active pass is extended.
    @discardableResult
    func redeemPass() -> Bool {
        guard spend(Self.passCost) else { return false }
        let start = max(Date(), passExpiry ?? .distantPast)
        let expiry = start.addingTimeInterval(TimeInterval(Self.passHours) * 3600)
        passExpiry = expiry
        defaults.set(expiry, forKey: Key.passExpiry)
        return true
    }

    // MARK: Interstitial pacing

    /// Counts finished sessions; returns true when a between-sessions ad may show
    /// (at most one every `every` sessions).
    func noteSessionFinished(every: Int = 3) -> Bool {
        let count = defaults.integer(forKey: Key.sessionsSinceInterstitial) + 1
        if count >= every {
            defaults.set(0, forKey: Key.sessionsSinceInterstitial)
            return true
        }
        defaults.set(count, forKey: Key.sessionsSinceInterstitial)
        return false
    }

    #if DEBUG
    func debugAddCredits(_ n: Int) {
        credits = min(Self.maxCredits, credits + n)
        defaults.set(credits, forKey: Key.credits)
    }

    /// Pretend enough videos were watched to trigger the thank-you offer.
    func debugTriggerThanksOffer() {
        defaults.removeObject(forKey: Key.offerNextAllowed)
        videosWatched = defaults.integer(forKey: Key.videosAtLastOffer) + Self.offerAfterVideos
        defaults.set(videosWatched, forKey: Key.videosWatched)
        checkThanksOffer()
    }
    #endif

    // MARK: Helpers

    private static var today: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

}
