import SwiftUI
import WidgetKit

/// Stillwave's widgets: a quick-start widget (Home Screen and Lock Screen), the Live
/// Activity for a running session, and, on iOS 18, a Start Sleep control for Control Center.
@main
struct StillwaveWidgetsBundle: WidgetBundle {
    var body: some Widget {
        widgets()
    }

    /// The iOS 18 check sits outside the bundle builder on purpose: an `if #available`
    /// inside `WidgetBundleBuilder` crashes on iOS 17 with some Xcode 16 SDKs.
    private func widgets() -> some Widget {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            return withControls
        } else {
            return standard
        }
        #else
        return standard
        #endif
    }

    @WidgetBundleBuilder
    private var standard: some Widget {
        QuickStartWidget()
        SessionLiveActivityWidget()
    }

    #if compiler(>=6.0)
    @available(iOS 18.0, *)
    @WidgetBundleBuilder
    private var withControls: some Widget {
        QuickStartWidget()
        SessionLiveActivityWidget()
        StartSleepControl()
    }
    #endif
}
