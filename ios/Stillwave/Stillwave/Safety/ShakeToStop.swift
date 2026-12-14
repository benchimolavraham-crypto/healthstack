import UIKit

extension Notification.Name {
    /// Posted when the user shakes the device. The player treats it as an emergency stop.
    static let stillwaveDeviceDidShake = Notification.Name("StillwaveDeviceDidShake")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .stillwaveDeviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}
