import AVFoundation

/// Thin wrapper around the rear LED torch. It does not decide *what* level to use
/// (SessionController + LightSafety do); it only enforces the absolute ceiling and
/// guarantees the torch can always be switched off.
@MainActor
final class TorchController {
    private let device: AVCaptureDevice? = AVCaptureDevice.default(for: .video)
    private(set) var isOn = false
    private(set) var currentLevel: Float = 0

    static var isSupported: Bool {
        guard let device = AVCaptureDevice.default(for: .video) else { return false }
        return device.hasTorch && device.isTorchModeSupported(.on)
    }

    /// Sets the torch level. Returns false if the torch is unavailable
    /// (e.g. iOS has disabled it because the device is too hot).
    @discardableResult
    func apply(level requested: Float) -> Bool {
        guard let device, device.hasTorch else { return false }
        let level = min(requested, LightSafety.absoluteMaxTorchLevel, AVCaptureDevice.maxAvailableTorchLevel)
        if level < LightSafety.minimumTorchLevel {
            turnOff()
            return true
        }
        guard device.isTorchAvailable else {
            turnOff()
            return false
        }
        if isOn && abs(level - currentLevel) < 0.004 { return true }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            try device.setTorchModeOn(level: level)
            currentLevel = level
            isOn = true
            return true
        } catch {
            isOn = device.torchMode == .on
            return false
        }
    }

    /// Always safe to call; it checks the hardware state, not only our flag.
    func turnOff() {
        isOn = false
        currentLevel = 0
        guard let device, device.hasTorch, device.torchMode != .off else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = .off
            device.unlockForConfiguration()
        } catch {
            // Nothing else we can do; iOS also turns the torch off when the app terminates.
        }
    }
}
