import SwiftUI

struct PlayerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Prefs.showCaptions) private var showCaptions = true
    @AppStorage(Prefs.shakeToStop) private var shakeToStop = true
    @State private var dimmed = false
    @State private var showMixer = false

    var body: some View {
        let session = model.session
        let mode = session.config.mode

        ZStack {
            Theme.background.ignoresSafeArea()
            // "Wake me gently": a slow, warm sunrise glow (only during the sunrise).
            SunriseGlowLayer(runner: session.gentleWake)

            if session.isActive {
                // Background glow (full screen, behind everything).
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: session.phase != .running)) { _ in
                    let t = session.displayElapsed()
                    let level = reduceMotion ? 0.5 : session.config.breath.state(at: t).level
                    if session.screenGlowEnabled {
                        AmbientGlow(color: mode.tint, level: level * session.lightFade(at: t))
                    }
                }

                // Foreground: one vertical layout so the caption can never overlap the clock.
                GeometryReader { geometry in
                    // The orb takes whatever height the fixed elements leave (≈510 pt), so nothing
                    // overflows on small screens such as the 4.7" iPhone SE.
                    let orbSize = min(260, max(110, geometry.size.height - 510))
                    VStack(spacing: 0) {
                        topBar(session: session)
                        Spacer(minLength: 8)
                        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: session.phase != .running)) { _ in
                            let t = session.displayElapsed()
                            let breath = session.config.breath.state(at: t)
                            let level = reduceMotion ? 0.5 : breath.level
                            let fade = session.lightFade(at: t)
                            // Pomodoro: show the round instead of the breath, and count down the block.
                            let stage = session.pomodoroStage(at: t)
                            let stageLabel = stage?.label ?? breath.label
                            let clockSeconds = session.clockSeconds(at: t)
                            let clockLabel: String = stage == nil
                                ? "\(clockSeconds / 60) minutes remaining"
                                : "\(stageLabel), \(clockSeconds / 60) minutes left in this block"
                            VStack(spacing: 14) {
                                BreathingOrb(colors: mode.gradient, level: level,
                                             intensity: session.screenGlowEnabled ? max(0.25, fade) : 0.6)
                                    .scaleEffect(orbSize / 300)
                                    .frame(width: orbSize, height: orbSize)
                                Text(session.phase == .paused ? "Paused" : stageLabel)
                                    .font(Theme.label(13))
                                    .tracking(2)
                                    .textCase(.uppercase)
                                    .foregroundStyle(Theme.secondaryText)
                                    .animation(.easeInOut(duration: 0.6), value: stageLabel)
                                Text(formatClock(clockSeconds))
                                    .font(Theme.numeric(54))
                                    .foregroundStyle(Theme.primaryText)
                                    .accessibilityLabel(clockLabel)
                            }
                        }
                        captionArea(session: session)
                        Spacer(minLength: 8)
                        controls(session: session)
                    }
                }

                if dimmed {
                    Color.black.opacity(0.94)
                        .ignoresSafeArea()
                        .onTapGesture { withAnimation { dimmed = false } }
                        .overlay(alignment: .top) {
                            Text("Tap to brighten")
                                .font(Theme.label(11))
                                .foregroundStyle(Theme.tertiaryText.opacity(0.5))
                                .padding(.top, 70)
                        }
                        .transition(.opacity)
                }

                // The stop control is always on top, including over the dimmed overlay.
                VStack {
                    Spacer()
                    stopButton(session: session)
                }
            } else {
                SessionSummaryView(phase: session.phase, seconds: session.finalSeconds, mode: mode,
                                   recordID: session.lastRecordID) {
                    session.dismiss()
                    showBetweenSessionsAd(after: mode)
                }
                .safeAreaInset(edge: .top) { GentleWakeNightBanner(runner: session.gentleWake) }
            }
        }
        .statusBarHidden(dimmed)
        .onReceive(NotificationCenter.default.publisher(for: .stillwaveDeviceDidShake)) { _ in
            if shakeToStop { session.stop() }
        }
        .sheet(isPresented: $showMixer) {
            MixerSheet()
                .environment(model)
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
    }

    /// Fixed-height area under the clock, so the layout doesn't jump when guidance appears.
    /// An occasional muted ad once the summary closes: free users only, never after Sleep,
    /// at most one every three sessions, and only after the player has gone.
    private func showBetweenSessionsAd(after mode: SessionMode) {
        guard !model.hasPremiumAccess, mode != .sleep, AdsConfiguration.interstitialEnabled,
              model.rewards.noteSessionFinished() else { return }
        let ads = model.ads
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            ads.showInterstitialIfReady()
        }
    }

    private func captionArea(session: SessionController) -> some View {
        ZStack {
            if showCaptions, let caption = session.caption {
                Text(caption)
                    .font(Theme.title(17))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(4)
                    .minimumScaleFactor(0.8)
                    .transition(.opacity)
                    .id(caption)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88)
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .animation(.easeInOut(duration: 0.8), value: session.caption)
    }

    private func topBar(session: SessionController) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(session.playerTitle)
                    .font(Theme.title(18))
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                Text(session.playerSubtitle)
                    .font(Theme.label(11))
                    .foregroundStyle(Theme.tertiaryText)
            }
            statusChips(session: session)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    @ViewBuilder
    private func statusChips(session: SessionController) -> some View {
        let chips = statusItems(session: session)
        if !chips.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(chips, id: \.text) { item in
                    Chip(text: item.text, systemImage: item.symbol, color: item.color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct StatusItem {
        let text: String
        let symbol: String
        let color: Color
    }

    private func statusItems(session: SessionController) -> [StatusItem] {
        var items: [StatusItem] = []
        if let notice = session.notice {
            items.append(StatusItem(text: notice, symbol: "exclamationmark.circle", color: Theme.warning))
        }
        if session.config.binauralEnabled && !session.headphonesConnected {
            items.append(StatusItem(text: "Binaural beats need headphones", symbol: "headphones", color: Theme.secondaryText))
        }
        if let message = session.torchStatus.message {
            items.append(StatusItem(text: message, symbol: "flashlight.off.fill", color: Theme.warning))
        } else if session.torchStatus == .active {
            items.append(StatusItem(text: "Flashlight on · point away from eyes", symbol: "flashlight.on.fill", color: Theme.secondaryText))
        }
        if model.safety.isWarm {
            items.append(StatusItem(text: "iPhone is warm", symbol: "thermometer", color: Theme.warning))
        }
        return items
    }

    private func controls(session: SessionController) -> some View {
        HStack(spacing: 22) {
            roundButton(symbol: "slider.horizontal.3", label: "Sound mixer") { showMixer = true }
            Button { session.togglePause() } label: {
                Image(systemName: session.phase == .paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(Color.black.opacity(0.85))
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(Theme.primaryText))
            }
            .accessibilityLabel(session.phase == .paused ? "Resume" : "Pause")
            if session.lightsAvailable {
                roundButton(symbol: "lightbulb.slash", label: "Turn lights off") { session.turnLightsOff() }
            } else {
                roundButton(symbol: "moon", label: "Dim screen") { withAnimation { dimmed = true } }
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 88)
    }

    private func roundButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .light))
                .foregroundStyle(Theme.primaryText)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Theme.surfaceStrong))
        }
        .accessibilityLabel(label)
    }

    private func stopButton(session: SessionController) -> some View {
        Button { session.stop() } label: {
            HStack(spacing: 10) {
                Image(systemName: "stop.fill")
                Text("End")
            }
            .font(Theme.label(16))
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 34)
            .padding(.vertical, 15)
            .background(Capsule().fill(Theme.danger.opacity(0.14)))
            .overlay(Capsule().strokeBorder(Theme.danger.opacity(0.35), lineWidth: 0.5))
        }
        .accessibilityLabel("End session now")
        .accessibilityHint("Immediately stops all sound and light")
        .padding(.bottom, 24)
    }
}

struct MixerSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var session = model.session
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Mixer").font(Theme.display(26)).foregroundStyle(Theme.primaryText)
                LabeledSlider(title: "Volume", value: $session.masterVolume,
                              valueText: "\(Int(session.masterVolume * 100))%")
                Picker("Music", selection: $session.config.music) {
                    ForEach(session.config.mode.musicStyles) { Text($0.shortTitle).tag($0) }
                }
                .pickerStyle(.segmented)
                if session.config.music != .off {
                    LabeledSlider(title: "Music level", value: $session.config.musicLevel,
                                  valueText: "\(Int(session.config.musicLevel * 100))%")
                }
                Picker("Beat", selection: $session.config.rhythm) {
                    ForEach(session.config.mode.rhythmStyles) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if session.config.rhythm != .off {
                    LabeledSlider(title: "Beat level", value: $session.config.rhythmLevel,
                                  valueText: "\(Int(session.config.rhythmLevel * 100))%")
                }
                Picker("Chant", selection: $session.config.chant) {
                    ForEach(ChantStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if session.config.chant != .off {
                    LabeledSlider(title: "Chant level", value: $session.config.chantLevel,
                                  valueText: "\(Int(session.config.chantLevel * 100))%")
                }
                Toggle("Binaural beats", isOn: $session.config.binauralEnabled)
                    .font(Theme.body(15))
                if session.config.binauralEnabled {
                    LabeledSlider(title: "Tone level", value: $session.config.toneLevel,
                                  valueText: "\(Int(session.config.toneLevel * 100))%")
                    LabeledSlider(title: "Beat frequency", value: $session.config.beatHz, range: 1...40, step: 0.5,
                                  valueText: String(format: "%.1f Hz · %@", session.config.beatHz, BeatBand.name(for: session.config.beatHz)))
                    LabeledSlider(title: "Carrier tone", value: $session.config.carrierHz, range: 120...400, step: 5,
                                  valueText: "\(Int(session.config.carrierHz)) Hz")
                }
                Picker("Noise", selection: $session.config.noise) {
                    ForEach(NoiseColor.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if session.config.noise != .off {
                    LabeledSlider(title: "Noise level", value: $session.config.noiseLevel,
                                  valueText: "\(Int(session.config.noiseLevel * 100))%")
                }
                Text("Keep the volume at a comfortable, low level, especially with headphones.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            }
            .padding(24)
        }
    }
}

struct SessionSummaryView: View {
    let phase: SessionPhase
    let seconds: TimeInterval
    let mode: SessionMode
    /// The saved history entry, for the optional mood check-in (nil for very short sessions).
    var recordID: UUID? = nil
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: recordID == nil ? 26 : 20) {
            Spacer()
            BreathingOrb(colors: mode.gradient, level: 0.3, intensity: 0.5)
                .scaleEffect(recordID == nil ? 1 : 0.7)
                .frame(height: recordID == nil ? 240 : 170)
            Text(phase == .completed ? "Session complete" : "Session ended")
                .font(Theme.display(34))
                .foregroundStyle(Theme.primaryText)
            Text(minutesText)
                .font(Theme.body(16))
                .foregroundStyle(Theme.secondaryText)
            if let recordID {
                SessionCheckInView(recordID: recordID, tint: mode.tint)
            }
            Spacer()
            Button("Done", action: onDone)
                .buttonStyle(PrimaryButtonStyle(tint: mode.tint))
                .padding(.horizontal, 24)
            AdSlot()
                .padding(.bottom, 24)
        }
    }

    private var minutesText: String {
        let minutes = Int((seconds / 60).rounded())
        if seconds < 60 { return "Less than a minute of \(mode.title.lowercased())" }
        return "\(minutes) minute\(minutes == 1 ? "" : "s") of \(mode.title.lowercased())"
    }
}
