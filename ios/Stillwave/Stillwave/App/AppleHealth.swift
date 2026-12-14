import Foundation
#if canImport(HealthKit)
import HealthKit
#endif

/// Optional, opt-in: writes finished sessions to Apple Health as Mindful Minutes.
/// Stillwave only ever writes this one type, never reads anything from Health, and never
/// sends it anywhere. Permission is requested only when the person turns the toggle on.
enum AppleHealth {
    static let enabledKey = "health.saveMindfulMinutes"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    #if canImport(HealthKit)
    private static let store = HKHealthStore()

    private static var mindfulType: HKCategoryType? {
        HKObjectType.categoryType(forIdentifier: .mindfulSession)
    }
    #endif

    /// Whether this device has the Health app at all.
    static var isAvailable: Bool {
        #if canImport(HealthKit)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    /// Whether Stillwave currently may write Mindful Minutes.
    static var canWrite: Bool {
        #if canImport(HealthKit)
        guard isAvailable, let type = mindfulType else { return false }
        return store.authorizationStatus(for: type) == .sharingAuthorized
        #else
        return false
        #endif
    }

    /// Asks for permission to write Mindful Minutes (iOS shows its own sheet once).
    /// Returns true when writing is allowed.
    static func requestWriteAccess() async -> Bool {
        #if canImport(HealthKit)
        guard isAvailable, let type = mindfulType else { return false }
        let share: Set<HKSampleType> = [type]
        let read: Set<HKObjectType> = []
        do {
            try await store.requestAuthorization(toShare: share, read: read)
        } catch {
            return false
        }
        return store.authorizationStatus(for: type) == .sharingAuthorized
        #else
        return false
        #endif
    }

    /// Saves one mindful session if the person has turned the setting on.
    static func saveMindfulSessionIfEnabled(start: Date, end: Date) {
        guard isEnabled, end.timeIntervalSince(start) >= 30 else { return }
        #if canImport(HealthKit)
        guard isAvailable, let type = mindfulType,
              store.authorizationStatus(for: type) == .sharingAuthorized else { return }
        let sample = HKCategorySample(type: type, value: HKCategoryValue.notApplicable.rawValue,
                                      start: start, end: end)
        store.save(sample) { _, _ in }
        #endif
    }
}
