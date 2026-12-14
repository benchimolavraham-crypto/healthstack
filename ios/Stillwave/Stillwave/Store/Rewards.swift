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

    private enum Key {
        static let credits = "rewardCredits"
        static let started = "rewardStarted"
        static let adsDay = "rewardAdsDay"
        static let adsToday = "rewardAdsToday"
        static let passExpiry = "rewardPassExpiry"
        static let sessionsSinceInterstitial = "sessionsSinceInterstitial"
    }

    private let defaults = UserDefaults.standard
    private(set) var credits: Int
    private var adsCount: Int
    private var adsDay: String
    private(set) var passExpiry: Date?

    init() {
        if !defaults.bool(forKey: Key.started) {
            defaults.set(true, forKey: Key.started)
            defaults.set(Self.welcomeCredits, forKey: Key.credits)
        }
        credits = defaults.integer(forKey: Key.credits)
        passExpiry = defaults.object(forKey: Key.passExpiry) as? Date
        adsDay = defaults.string(forKey: Key.adsDay) ?? ""
        adsCount = defaults.integer(forKey: Key.adsToday)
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
    #endif

    // MARK: Helpers

    private static var today: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

}
