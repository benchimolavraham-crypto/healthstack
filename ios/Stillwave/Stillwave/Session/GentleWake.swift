import AVFoundation
import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
#endif

// MARK: Settings

/// "Wake me gently": an optional wake time for Sleep sessions. Off by default.
///
/// Two layers, so the person wakes either way:
/// 1. A sunrise inside the app. Over the last minutes before the wake time, singing bowls
///    and soft bells rise slowly and, if the screen is on, a warm glow brightens. This only
///    plays while Stillwave is still running (the Sleep session, or the optional soft sound
///    that carries on after it, keeps it awake in the background).
/// 2. A real backup alarm at the wake time: an AlarmKit alarm on iOS 26 and later, or a
///    local notification with a sound on earlier versions. Scheduled on this iPhone only.
///
/// The wake-up is armed when a Sleep session starts, for the next time the clock reaches
/// the chosen time. Turning the setting off, or changing the time, cancels or replaces it.
enum GentleWake {
    static let enabledKey = "wake.enabled"
    static let hourKey = "wake.hour"
    static let minuteKey = "wake.minute"
    static let sunriseMinutesKey = "wake.sunriseMinutes"
    static let nightSoundKey = "wake.nightSound"
    /// When the armed wake-up is due (seconds since 1970), so it survives a relaunch.
    static let armedAtKey = "wake.armedAt"

    static let defaultHour = 7
    static let defaultMinute = 0
    static let defaultSunriseMinutes = 15
    static let sunriseOptions: [Int] = [10, 15, 20]
    /// After the wake time the in-app sunrise keeps playing this long, then ends by itself.
    static let afterWakeSeconds: TimeInterval = 10 * 60

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static var hour: Int {
        (UserDefaults.standard.object(forKey: hourKey) as? NSNumber)?.intValue ?? defaultHour
    }

    static var minute: Int {
        (UserDefaults.standard.object(forKey: minuteKey) as? NSNumber)?.intValue ?? defaultMinute
    }

    static var sunriseMinutes: Int {
        let stored = (UserDefaults.standard.object(forKey: sunriseMinutesKey) as? NSNumber)?.intValue ?? defaultSunriseMinutes
        return min(max(stored, 10), 20)
    }

    /// The soft sound that carries on after a Sleep session, so the sunrise can play.
    static var nightSound: Bool {
        (UserDefaults.standard.object(forKey: nightSoundKey) as? NSNumber)?.boolValue ?? true
    }

    /// The sunrise glow is a light effect: off for anyone whose health check restricts light.
    static var glowAllowed: Bool {
        SafetyScreening.isComplete && !SafetyScreening.lightRestricted
    }

    /// The next time the clock reaches the chosen wake time.
    static func nextWakeDate(after now: Date = Date()) -> Date {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        components.second = 0
        let next: Date? = Calendar.current.nextDate(after: now, matching: components, matchingPolicy: .nextTime)
        return next ?? now.addingTimeInterval(8 * 3600)
    }

    /// The armed wake time, if there is one and its morning hasn't finished yet.
    static var armedDate: Date? {
        let stored = UserDefaults.standard.double(forKey: armedAtKey)
        guard stored > 0 else { return nil }
        let date = Date(timeIntervalSince1970: stored)
        return date.addingTimeInterval(afterWakeSeconds) > Date() ? date : nil
    }

    /// "7:00 AM" style text for the chosen wake time.
    static var timeText: String {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let date = Calendar.current.date(from: components) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: Backup alarm

/// Schedules the backup alarm at the wake time: AlarmKit where available, otherwise a
/// local notification (with two gentle repeats a few minutes later).
@MainActor
enum WakeAlarm {
    enum Outcome: Equatable {
        case alarm          // a real system alarm (iOS 26+)
        case notification   // a notification with the default sound
        case notAllowed     // permission was refused: only the in-app sunrise remains
        case superseded     // replaced or cancelled while it was being scheduled
    }

    enum Permission: Equatable {
        case allowed, denied, notAsked
    }

    private static let notificationIDs: [String] = ["stillwave.wake.0", "stillwave.wake.1", "stillwave.wake.2"]
    private static let followUpOffsets: [TimeInterval] = [0, 3 * 60, 8 * 60]
    private static let alarmIDsKey = "wake.alarmIDs"
    /// Bumped by every schedule and cancel, so a slow schedule can't outlive a newer request.
    private static var generation = 0

    /// True when the backup is a real alarm (iOS 26 and later with AlarmKit).
    nonisolated static var usesSystemAlarm: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    static func permission() async -> Permission {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let alarms = AlarmKitWake.permission()
            if alarms != .denied { return alarms }
            // Alarms refused: the backup falls back to a notification, if that's allowed.
        }
        #endif
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .allowed
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    /// Asks once (alarms on iOS 26+, notifications before). Returns whether it's allowed.
    static func requestAuthorization() async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            if await AlarmKitWake.requestAuthorization() { return true }
            // Alarms refused: a notification is still better than nothing.
            return await Notifications.requestAuthorization()
        }
        #endif
        return await Notifications.requestAuthorization()
    }

    /// Schedules the backup for `date`, replacing any earlier one.
    static func schedule(at date: Date) async -> Outcome {
        cancel()
        let ticket = generation
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: GentleWake.armedAtKey)

        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            if let id = await AlarmKitWake.schedule(at: date) {
                guard ticket == generation else {
                    AlarmKitWake.cancel(id: id)
                    return .superseded
                }
                var ids = UserDefaults.standard.stringArray(forKey: alarmIDsKey) ?? []
                ids.append(id.uuidString)
                UserDefaults.standard.set(ids, forKey: alarmIDsKey)
                return .alarm
            }
            guard ticket == generation else { return .superseded }
        }
        #endif

        let allowed = await Notifications.requestAuthorization()
        guard ticket == generation else { return .superseded }
        guard allowed else { return .notAllowed }
        addNotifications(at: date)
        return .notification
    }

    /// Cancels the backup alarm and any of its pending (or delivered) notifications.
    static func cancel() {
        generation &+= 1
        Notifications.cancel(ids: notificationIDs)
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            for text in UserDefaults.standard.stringArray(forKey: alarmIDsKey) ?? [] {
                if let id = UUID(uuidString: text) { AlarmKitWake.cancel(id: id) }
            }
        }
        #endif
        UserDefaults.standard.removeObject(forKey: alarmIDsKey)
        UserDefaults.standard.removeObject(forKey: GentleWake.armedAtKey)
    }

    private static func addNotifications(at date: Date) {
        let center = UNUserNotificationCenter.current()
        let time = date.formatted(date: .omitted, time: .shortened)
        for index in 0..<notificationIDs.count {
            let content = UNMutableNotificationContent()
            if index == 0 {
                content.title = "Good morning"
                content.body = "It's \(time). Time to wake up gently."
            } else {
                content.title = "Time to get up"
                content.body = "A gentle reminder from your wake-up at \(time)."
            }
            content.sound = .default
            // Lets the wake-up through a Focus where iOS allows it (needs the Time Sensitive
            // Notifications capability; without it iOS treats it as a normal notification).
            content.interruptionLevel = .timeSensitive
            let fireDate = date.addingTimeInterval(followUpOffsets[index])
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            let request = UNNotificationRequest(identifier: notificationIDs[index], content: content, trigger: trigger)
            center.add(request, withCompletionHandler: nil)
        }
    }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct WakeAlarmMetadata: AlarmMetadata {}

/// The AlarmKit part, kept apart so older SDKs and iOS versions never see it.
@available(iOS 26.0, *)
@MainActor
enum AlarmKitWake {
    static func permission() -> WakeAlarm.Permission {
        switch AlarmManager.shared.authorizationState {
        case .authorized: return .allowed
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    static func requestAuthorization() async -> Bool {
        switch permission() {
        case .allowed: return true
        case .denied: return false
        case .notAsked:
            do {
                let state = try await AlarmManager.shared.requestAuthorization()
                return state == .authorized
            } catch {
                return false
            }
        }
    }

    static func schedule(at date: Date) async -> UUID? {
        guard await requestAuthorization() else { return nil }
        let stopButton = AlarmButton(text: "Stop", textColor: .white, systemImageName: "sun.max")
        let alert = AlarmPresentation.Alert(title: "Good morning", stopButton: stopButton)
        let presentation = AlarmPresentation(alert: alert)
        let attributes = AlarmAttributes<WakeAlarmMetadata>(presentation: presentation,
                                                            metadata: WakeAlarmMetadata(),
                                                            tintColor: Color(red: 1.0, green: 0.72, blue: 0.45))
        let configuration = AlarmManager.AlarmConfiguration<WakeAlarmMetadata>(
            countdownDuration: nil,
            schedule: Alarm.Schedule.fixed(date),
            attributes: attributes,
            stopIntent: nil,
            secondaryIntent: nil)
        let id = UUID()
        do {
            _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
            return id
        } catch {
            return nil
        }
    }

    static func cancel(id: UUID) {
        try? AlarmManager.shared.cancel(id: id)
    }
}
#endif

// MARK: In-app sunrise

/// Runs the night and the sunrise. Owned by `SessionController`, which shares its sound
/// engine and tells it when sessions start and end.
///
/// * While a Sleep session plays, the sunrise adds soft bells over the session's sound.
/// * After a Sleep session completes (and "Soft sound until morning" is on), a very quiet
///   brown noise carries on so the app stays awake, then gives way to the sunrise: singing
///   bowls and bells that rise slowly until the wake time, and for a few minutes after.
/// * The screen glow is read by `SunriseGlowLayer`. It brightens over many minutes and
///   never flashes, and it's off for anyone whose health check restricts light.
@MainActor
@Observable
final class GentleWakeRunner {
    /// The armed wake time, or nil when no wake-up is set.
    private(set) var wakeDate: Date?
    /// True from the start of the sunrise until the morning ends.
    private(set) var sunriseActive = false
    /// True while the soft night sound is playing after a session.
    private(set) var nightSoundOn = false
    /// How the backup was scheduled for the armed wake time.
    private(set) var backup: WakeAlarm.Outcome?

    @ObservationIgnored private var engine: SoundEngine?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var sessionMode: SessionMode?
    @ObservationIgnored private var ownsEngine = false
    @ObservationIgnored private var nightStartedAt = Date()
    @ObservationIgnored private var nextBellAt: Date = .distantFuture
    @ObservationIgnored private var silencedByUser = false
    @ObservationIgnored private var appActive = true
    @ObservationIgnored private var holdingScreen = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private static let nightFadeInSeconds: TimeInterval = 90
    private static let nightLevel: Double = 0.3
    private static let sunriseRootMidi: Int32 = 55  // G3: a touch brighter than Sleep's D3

    init() {
        if GentleWake.isEnabled, let armed = GentleWake.armedDate {
            wakeDate = armed
            startTimer()
        }
        installObservers()
    }

    func attach(engine: SoundEngine) {
        self.engine = engine
    }

    // MARK: Session hooks

    /// A session is about to start (it takes over the sound engine). Sleep arms the wake-up.
    func sessionWillStart(mode: SessionMode) {
        releaseScreen()
        ownsEngine = false
        nightSoundOn = false
        sessionMode = mode
        guard mode == .sleep, GentleWake.isEnabled else { return }
        arm(at: GentleWake.nextWakeDate())
    }

    /// The session has ended and released the engine (it's winding down).
    func sessionDidFinish(completed: Bool) {
        let mode = sessionMode
        sessionMode = nil
        guard mode == .sleep, completed, let wakeDate else { return }
        let now = Date()
        let sunriseStart = wakeDate.addingTimeInterval(-Double(GentleWake.sunriseMinutes) * 60)
        guard now < wakeDate.addingTimeInterval(GentleWake.afterWakeSeconds) else { return }
        // Keep going if there's a night to bridge (and the person wants the soft sound),
        // or if the sunrise has already begun.
        if GentleWake.nightSound || now >= sunriseStart {
            takeOverEngine(withNightSound: GentleWake.nightSound)
        }
    }

    /// "Done" on the summary: the person is up, so the soft sound stops. The backup alarm
    /// stays set unless the wake time has already come.
    func endNight() {
        silencedByUser = true
        stopOwnSound()
        if let wakeDate, Date() >= wakeDate {
            finishMorning(cancelBackup: true)
        }
    }

    // MARK: Settings hooks

    /// Turned off in settings: cancel the alarm and stop any sunrise.
    func disarm() {
        WakeAlarm.cancel()
        stopOwnSound()
        wakeDate = nil
        backup = nil
        if sunriseActive { sunriseActive = false }
        stopTimer()
    }

    /// The wake time changed: move an armed wake-up (and its alarm) to the new time.
    func wakeTimeChanged() {
        guard wakeDate != nil, GentleWake.isEnabled else { return }
        arm(at: GentleWake.nextWakeDate())
    }

    /// 0…1 warmth of the sunrise glow at `date`. Rises smoothly over the whole sunrise.
    func glowLevel(at date: Date) -> Double {
        guard sunriseActive, let wakeDate, GentleWake.glowAllowed else { return 0 }
        let seconds = Double(GentleWake.sunriseMinutes) * 60
        let progress = (date.timeIntervalSince(wakeDate) + seconds) / seconds
        return LightSafety.smoothstep(progress)
    }

    // MARK: Arming

    private func arm(at date: Date) {
        wakeDate = date
        silencedByUser = false
        nextBellAt = .distantFuture
        backup = nil
        if sunriseActive { sunriseActive = false }
        startTimer()
        Task { @MainActor [weak self] in
            let outcome = await WakeAlarm.schedule(at: date)
            guard let self, outcome != .superseded, self.wakeDate == date else { return }
            self.backup = outcome
        }
    }

    private func finishMorning(cancelBackup: Bool) {
        stopOwnSound()
        if cancelBackup {
            WakeAlarm.cancel()
        } else {
            UserDefaults.standard.removeObject(forKey: GentleWake.armedAtKey)
        }
        wakeDate = nil
        backup = nil
        if sunriseActive { sunriseActive = false }
        stopTimer()
    }

    // MARK: Clock

    private func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func update() {
        guard let wakeDate else {
            stopTimer()
            return
        }
        let now = Date()
        let sunriseSeconds = Double(GentleWake.sunriseMinutes) * 60
        let sunriseStart = wakeDate.addingTimeInterval(-sunriseSeconds)
        if now >= wakeDate.addingTimeInterval(GentleWake.afterWakeSeconds) {
            // The morning is over; the backup alarm has already rung by now.
            finishMorning(cancelBackup: false)
            return
        }
        let inSunrise = now >= sunriseStart
        if sunriseActive != inSunrise { sunriseActive = inSunrise }
        let progress = min(max(now.timeIntervalSince(sunriseStart) / sunriseSeconds, 0), 1)

        if let mode = sessionMode {
            // A session owns the sound. Only a Sleep session gets the sunrise, as soft bells.
            if mode == .sleep && inSunrise { ringBellIfDue(now: now, progress: progress) }
            return
        }
        if !ownsEngine {
            // Stillwave is open on screen but quiet: start the sunrise if the person
            // hasn't already stopped the sound tonight.
            guard inSunrise, appActive, !silencedByUser else { return }
            takeOverEngine(withNightSound: false)
            guard ownsEngine else { return }
        }
        applyMix(now: now, progress: progress, inSunrise: inSunrise)
        if inSunrise { ringBellIfDue(now: now, progress: progress) }
        holdScreen(inSunrise)
    }

    // MARK: Sound

    private var userVolume: Double {
        Prefs.double(Prefs.masterVolume, default: Prefs.defaultMasterVolume)
    }

    private func takeOverEngine(withNightSound: Bool) {
        guard let engine else { return }
        do {
            try engine.start()
        } catch {
            return
        }
        ownsEngine = true
        nightSoundOn = withNightSound
        nightStartedAt = Date()
        engine.set(.master, 0)
        engine.set(.tone, 0)
        engine.set(.beat, 0)
        engine.set(.white, 0)
        engine.set(.pink, 0)
        engine.set(.brown, 0.5)
        engine.set(.duck, 1)
        engine.set(.bell, 0)
        engine.setMusicLevel(0)
        engine.setMusicBreath(level: nil, exhaleCount: 0)
        engine.setLayers(rhythm: .off, chant: .off, rootMidi: Self.sunriseRootMidi,
                         rhythmLevel: 0, chantLevel: 0, heartbeatBPM: 60)
        startTimer()
    }

    /// Night: a very quiet brown noise, faded in over a minute and a half. Sunrise: the
    /// noise eases away while singing bowls rise from almost nothing.
    private func applyMix(now: Date, progress: Double, inSunrise: Bool) {
        guard let engine else { return }
        let volume = userVolume
        var night: Double = 0
        if nightSoundOn {
            let fadeIn = min(1, max(0, now.timeIntervalSince(nightStartedAt)) / Self.nightFadeInSeconds)
            night = Self.nightLevel * volume * fadeIn
        }
        let rise = inSunrise ? LightSafety.smoothstep(progress) : 0
        engine.set(.master, night * (1 - rise))
        if inSunrise {
            engine.setMusic(style: .bowls, rootMidi: Self.sunriseRootMidi, calm: false)
            engine.setMusicLevel(volume * (0.06 + 0.44 * rise))
        } else {
            engine.setMusicLevel(0)
        }
    }

    /// Soft bells, far apart at first (about every 75 s) and closer by the wake time (20 s),
    /// growing from barely there to a gentle ring.
    private func ringBellIfDue(now: Date, progress: Double) {
        guard let engine else { return }
        if nextBellAt == .distantFuture { nextBellAt = now.addingTimeInterval(20) }
        guard now >= nextBellAt else { return }
        engine.set(.bell, 0.12 + 0.43 * progress)
        engine.ringBell()
        nextBellAt = now.addingTimeInterval(75 - 55 * progress)
    }

    private func stopOwnSound() {
        nightSoundOn = false
        releaseScreen()
        guard ownsEngine else { return }
        ownsEngine = false
        guard sessionMode == nil, let engine else { return }
        engine.set(.master, 0)
        engine.set(.bell, 0)
        engine.setMusicLevel(0)
        engine.stop(after: 1.5)
    }

    // MARK: Screen

    /// Keeps the screen from locking during the sunrise, but only if it's already on.
    private func holdScreen(_ wanted: Bool) {
        let hold = wanted && appActive && sessionMode == nil
        guard hold != holdingScreen else { return }
        holdingScreen = hold
        UIApplication.shared.isIdleTimerDisabled = hold
    }

    private func releaseScreen() {
        guard holdingScreen else { return }
        holdingScreen = false
        if sessionMode == nil { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: System events

    private func installObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.becameActive() }
        })
        observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resignedActive() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            MainActor.assumeIsolated { self?.interruptionChanged(typeRaw: type) }
        })
    }

    private func becameActive() {
        appActive = true
        // Opened at or after the wake time: the person is up, so the repeat
        // notifications aren't needed any more. The sunrise plays on until "Done".
        if let wakeDate, Date() >= wakeDate {
            WakeAlarm.cancel()
        }
    }

    private func resignedActive() {
        appActive = false
        releaseScreen()
    }

    private func interruptionChanged(typeRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
        if type == .ended && ownsEngine && sessionMode == nil {
            try? engine?.start()
        }
    }
}
