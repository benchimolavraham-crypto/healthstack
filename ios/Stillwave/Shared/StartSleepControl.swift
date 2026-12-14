#if compiler(>=6.0)
import AppIntents
import SwiftUI
import WidgetKit

/// "Start Sleep" for Control Center, the Lock Screen and the Action button (iOS 18).
/// It runs `StartSleepIntent`, which opens Stillwave on the Sleep setup with your last
/// settings. Compiled into both the app and the widget extension, as controls that open
/// their app need to be.
@available(iOS 18.0, *)
struct StartSleepControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WidgetKinds.sleepControl) {
            ControlWidgetButton(action: StartSleepIntent()) {
                Label("Start Sleep", systemImage: "moon.stars")
            }
        }
        .displayName("Start Sleep")
        .description("Opens Stillwave ready for a Sleep session with your last settings.")
    }
}
#endif
