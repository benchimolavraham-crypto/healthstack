import SwiftUI

/// "Wake me gently" settings. Pushed from Settings › Sessions, and shown as a sheet from
/// the Sleep setup screen.
struct GentleWakeSettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(GentleWake.enabledKey) private var enabled = false
    @AppStorage(GentleWake.hourKey) private var hour = GentleWake.defaultHour
    @AppStorage(GentleWake.minuteKey) private var minute = GentleWake.defaultMinute
    @AppStorage(GentleWake.sunriseMinutesKey) private var sunriseMinutes = GentleWake.defaultSunriseMinutes
    @AppStorage(GentleWake.nightSoundKey) private var nightSound = true
    @State private var permission: WakeAlarm.Permission = .notAsked

    var body: some View {
        Form {
            Section {
                Toggle("Wake me gently", isOn: Binding(
                    get: { enabled },
                    set: { setEnabled($0) }
                ))
                if enabled {
                    DatePicker("Wake time", selection: timeBinding, displayedComponents: .hourAndMinute)
                    Picker("Sunrise", selection: $sunriseMinutes) {
                        ForEach(GentleWake.sunriseOptions, id: \.self) { minutes in
                            Text("\(minutes) min").tag(minutes)
                        }
                    }
                    Toggle("Soft sound until morning", isOn: $nightSound)
                }
            } header: {
                Text("Gentle wake-up")
            } footer: {
                Text(enabled
                     ? "Each time you start a Sleep session, Stillwave sets a wake-up for the next \(GentleWake.timeText)."
                     : "Off. When it's on, starting a Sleep session also sets a gentle wake-up for the morning.")
            }

            if enabled {
                Section("How it works") {
                    explanation("sunrise", sunriseText)
                    explanation("moon.zzz", nightText)
                    explanation("alarm", backupText)
                    if let wake = model.session.gentleWake.wakeDate {
                        LabeledContent("Next wake-up", value: wake.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Wake me gently")
        .navigationBarTitleDisplayMode(.inline)
        .task { permission = await WakeAlarm.permission() }
    }

    private var sunriseText: String {
        let sound = "Over the last \(sunriseMinutes) minutes, singing bowls and soft bells rise slowly."
        let glow: String = GentleWake.glowAllowed
            ? "If the screen is on, a warm glow brightens with them. It never flashes."
            : "The screen glow stays off because of your health & safety answers."
        return sound + " " + glow
    }

    private var nightText: String {
        if nightSound {
            return "After the session fades out, a very quiet brown noise keeps playing so Stillwave is still awake for the sunrise. It uses some battery, so a charger helps."
        }
        return "The session ends in silence as usual. The sunrise then plays only if Stillwave is still open at that time."
    }

    private var backupText: String {
        if permission == .denied {
            return WakeAlarm.usesSystemAlarm
                ? "Stillwave isn't allowed to set alarms or send notifications, so only the in-app sunrise will play. You can allow them in the iPhone Settings app."
                : "Notifications are off for Stillwave, so only the in-app sunrise will play. You can allow them in the iPhone Settings app under Notifications."
        }
        if WakeAlarm.usesSystemAlarm {
            return "A real alarm is also set for \(GentleWake.timeText), so you wake up even if Stillwave was closed overnight."
        }
        return "A notification with a sound is also set for \(GentleWake.timeText), with two gentle repeats, in case Stillwave was closed overnight. It follows your Focus and silent settings, so keep another alarm if you must wake on time."
    }

    private func explanation(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.footnote).foregroundStyle(.secondary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.warning)
        }
    }

    private var timeBinding: Binding<Date> {
        Binding<Date>(
            get: {
                var components = DateComponents()
                components.hour = hour
                components.minute = minute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                hour = parts.hour ?? GentleWake.defaultHour
                minute = parts.minute ?? GentleWake.defaultMinute
                model.session.gentleWake.wakeTimeChanged()
            }
        )
    }

    private func setEnabled(_ on: Bool) {
        guard on else {
            enabled = false
            model.session.gentleWake.disarm()
            return
        }
        enabled = true
        Task { @MainActor in
            // Ask now, not at bedtime. Even if it's refused, the in-app sunrise still works.
            _ = await WakeAlarm.requestAuthorization()
            permission = await WakeAlarm.permission()
        }
    }
}

/// The compact row on the Sleep setup screen. Opens the settings in a sheet.
struct GentleWakeCard: View {
    let tint: Color
    @Environment(AppModel.self) private var model
    @AppStorage(GentleWake.enabledKey) private var enabled = false
    @AppStorage(GentleWake.hourKey) private var hour = GentleWake.defaultHour
    @AppStorage(GentleWake.minuteKey) private var minute = GentleWake.defaultMinute
    @State private var showSettings = false

    var body: some View {
        Button { showSettings = true } label: {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: "sunrise")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Wake me gently").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
                        Text(enabled ? "Sunrise and alarm at \(timeText)" : "Off · optional sunrise and alarm")
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens wake-up settings")
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                GentleWakeSettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showSettings = false }
                        }
                    }
            }
            .environment(model)
            .preferredColorScheme(.dark)
        }
    }

    /// Reads hour and minute so the row updates when they change.
    private var timeText: String {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let date = Calendar.current.date(from: components) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// On the session summary after Sleep: when the wake-up is set, and what "Done" will do.
struct GentleWakeNightBanner: View {
    let runner: GentleWakeRunner

    var body: some View {
        if let wake = runner.wakeDate {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: runner.sunriseActive ? "sun.horizon" : "sunrise")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Theme.warning)
                VStack(alignment: .leading, spacing: 4) {
                    Text(runner.sunriseActive ? "Good morning" : "Waking you gently at \(wake.formatted(date: .omitted, time: .shortened))")
                        .font(Theme.title(16))
                        .foregroundStyle(Theme.primaryText)
                    Text(detail)
                        .font(Theme.body(12))
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 0.5))
            )
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }

    private var detail: String {
        let backup: String?
        switch runner.backup {
        case .alarm?: backup = "your alarm"
        case .notification?: backup = "your wake-up notification"
        default: backup = nil
        }
        if runner.sunriseActive {
            return "Tap Done when you're up. That stops the sound."
        }
        if runner.nightSoundOn {
            if let backup { return "A soft sound plays until the sunrise. Done stops the sound; \(backup) still rings." }
            return "A soft sound plays until the sunrise. Done stops it."
        }
        if let backup { return "Done won't change it: \(backup) still rings." }
        return "The sunrise plays if Stillwave is still open then."
    }
}

/// The warm sunrise glow behind the player and the summary. It brightens over the whole
/// sunrise (10–20 minutes), changing by a tiny amount each second, so it never flashes.
/// Off for anyone whose health & safety answers restrict light.
struct SunriseGlowLayer: View {
    let runner: GentleWakeRunner

    var body: some View {
        if runner.sunriseActive && GentleWake.glowAllowed {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                SunriseGlow(level: runner.glowLevel(at: context.date))
            }
        }
    }
}

private struct SunriseGlow: View {
    let level: Double

    var body: some View {
        let amount = min(max(level, 0), 1)
        ZStack {
            LinearGradient(colors: [Color(red: 1.0, green: 0.62, blue: 0.32).opacity(0.42 * amount),
                                    Color(red: 0.95, green: 0.45, blue: 0.42).opacity(0.16 * amount),
                                    .clear],
                           startPoint: .bottom, endPoint: .top)
            RadialGradient(colors: [Color(red: 1.0, green: 0.8, blue: 0.55).opacity(0.38 * amount), .clear],
                           center: .bottom, startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.linear(duration: 1), value: amount)
    }
}
