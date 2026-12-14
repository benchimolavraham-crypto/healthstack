import Foundation
import Observation
import UIKit

/// Watches the device's thermal state and battery, which gate the torch.
@MainActor
@Observable
final class SafetyMonitor {
    private(set) var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    private(set) var batteryLevel: Float = -1
    private(set) var isCharging = false

    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    func start() {
        guard tokens.isEmpty else { return }
        UIDevice.current.isBatteryMonitoringEnabled = true
        refresh()
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            ProcessInfo.thermalStateDidChangeNotification,
            UIDevice.batteryLevelDidChangeNotification,
            UIDevice.batteryStateDidChangeNotification,
        ]
        for name in names {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    func refresh() {
        let thermal = ProcessInfo.processInfo.thermalState
        if thermal != thermalState { thermalState = thermal }
        let level = UIDevice.current.batteryLevel
        if level != batteryLevel { batteryLevel = level }
        let state = UIDevice.current.batteryState
        let charging = state == .charging || state == .full
        if charging != isCharging { isCharging = charging }
    }

    /// Torch is only permitted at nominal or fair thermal state.
    var thermalAllowsTorch: Bool {
        thermalState == .nominal || thermalState == .fair
    }

    /// At "fair" the torch ceiling is halved to slow further heating.
    var torchCapFactor: Double {
        thermalState == .fair ? 0.5 : 1
    }

    var batteryTooLowForTorch: Bool {
        batteryLevel >= 0 && batteryLevel < LightSafety.lowBatteryCutoff && !isCharging
    }

    var isWarm: Bool {
        thermalState == .serious || thermalState == .critical
    }

    var thermalDescription: String {
        switch thermalState {
        case .nominal: return "Normal"
        case .fair: return "Slightly warm"
        case .serious: return "Warm"
        case .critical: return "Hot"
        @unknown default: return "Unknown"
        }
    }
}
