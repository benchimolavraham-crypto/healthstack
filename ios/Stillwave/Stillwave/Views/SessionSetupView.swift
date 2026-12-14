import SwiftUI

struct SessionSetupView: View {
    let mode: SessionMode
    let onBegin: (SessionConfiguration) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @State private var config: SessionConfiguration
    @State private var showPhotosensitivityWarning = false
    @State private var showUnlock = false
    @State private var beginAfterUnlock: Bool?
    /// Set when the setup was opened from a saved favorite.
    private let favoriteName: String?

    init(mode: SessionMode, initial preset: SessionConfiguration? = nil, favoriteName: String? = nil,
         onBegin: @escaping (SessionConfiguration) -> Void) {
        self.mode = mode
        self.onBegin = onBegin
        self.favoriteName = favoriteName
        var initial = preset ?? SessionConfiguration.load(for: mode)
        initial.mode = mode
        if SafetyScreening.lightRestricted { initial.light = .off }
        _config = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    guidanceCard
                    if config.pomodoro == nil { durationCard }
                    if mode == .focus {
                        PomodoroCard(config: $config, tint: mode.tint, showsFreeLimit: !model.hasPremiumAccess)
                    }
                    musicCard
                    soundCard
                    breathCard
                    lightCard
                    fadeCard
                    if mode == .sleep { GentleWakeCard(tint: mode.tint) }
                    Button("Begin") { tryBegin() }
                        .buttonStyle(PrimaryButtonStyle(tint: mode.tint))
                        .padding(.top, 6)
                    SaveFavoriteButton(config: config, tint: mode.tint)
                    Button("Restore defaults") { config = .defaults(for: mode) }
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(maxWidth: .infinity)
                }
                .padding(20)
            }
            .background(
                ZStack {
                    Theme.background
                    LinearGradient(colors: [mode.tint.opacity(0.22), .clear], startPoint: .top, endPoint: .center)
                }
                .ignoresSafeArea()
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .sheet(isPresented: $showUnlock, onDismiss: {
            guard let unlocked = beginAfterUnlock else { return }
            beginAfterUnlock = nil
            begin(unlocked: unlocked)
        }) {
            LongSessionUnlockView(minutes: needsLongUnlock ? config.minutes : nil,
                                  voiceName: premiumVoice?.name,
                                  tint: mode.tint) { unlocked in
                // Declined: a free session (free length; the free voice plays automatically).
                if !unlocked {
                    if var plan = config.pomodoro {
                        // Pomodoro sets the length from its rounds, so shorten the plan itself:
                        // one 25 / 5 round fits the free length.
                        plan.cycles = 1
                        if plan.totalMinutes > Rewards.freeMinuteLimit {
                            plan.focusMinutes = PomodoroPlan.standard.focusMinutes
                            plan.breakMinutes = PomodoroPlan.breakMinutes(forFocus: plan.focusMinutes)
                        }
                        config.pomodoro = plan
                        config.minutes = plan.totalMinutes
                    } else {
                        config.minutes = min(config.minutes, Rewards.freeMinuteLimit)
                    }
                }
                beginAfterUnlock = unlocked
            }
            .environment(model)
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showPhotosensitivityWarning) {
            PhotosensitivityWarningView(
                onAccept: {
                    UserDefaults.standard.set(Prefs.currentPhotosensitivityAckVersion, forKey: Prefs.photosensitivityAckVersion)
                    showPhotosensitivityWarning = false
                },
                onDecline: {
                    config.light = .screen
                    showPhotosensitivityWarning = false
                }
            )
        }
    }

    /// Free sessions longer than the limit need a credit, a day pass or Premium.
    private var needsUnlock: Bool {
        !model.hasPremiumAccess && (needsLongUnlock || premiumVoice != nil)
    }

    private var needsLongUnlock: Bool { config.minutes > Rewards.freeMinuteLimit }

    /// The chosen guide voice, when it's a Premium voice and this session is guided.
    private var premiumVoice: NaturalVoice? {
        guard config.guided,
              let voice = GuideVoiceChoice(storedValue: UserDefaults.standard.string(forKey: Prefs.guideVoice)).naturalVoice,
              voice.isPremium else { return nil }
        // A story this voice hasn't recorded yet is read by the iPhone voice: nothing to unlock.
        if let story = ScriptLibrary.story(for: config) {
            guard let first = story.firstLine, voice.recording(for: first) != nil else { return nil }
        }
        return voice
    }

    private func tryBegin() {
        if needsUnlock { showUnlock = true } else { begin() }
    }

    private func begin(unlocked: Bool = false) {
        config.save()
        var session = config
        session.premiumUnlocked = unlocked ? true : nil
        onBegin(session)
        dismiss()
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: mode.symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(mode.tint)
            Text(mode.title).font(Theme.display(34)).foregroundStyle(Theme.primaryText)
            Text(mode.subtitle).font(Theme.body(15)).foregroundStyle(Theme.secondaryText)
            if let favoriteName {
                Chip(text: favoriteName, systemImage: "star.fill", color: mode.tint)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var guidanceCard: some View {
        if config.pomodoro != nil {
            Card {
                SectionLabel(text: "Guidance")
                Text("Pomodoro rounds run without voice guidance: a soft bell marks each change between focus and break.")
                    .font(Theme.body(13)).foregroundStyle(Theme.tertiaryText)
            }
        } else {
            guidanceChoiceCard
        }
    }

    private var guidanceChoiceCard: some View {
        Card {
            SectionLabel(text: "Guidance")
            Picker("Guidance", selection: $config.guided) {
                Text("Guided voice").tag(true)
                Text("Unguided").tag(false)
            }
            .pickerStyle(.segmented)
            if config.guided {
                Text(guidanceDescription)
                    .font(Theme.body(13)).foregroundStyle(Theme.tertiaryText)
                storyPicker
            } else {
                Toggle(isOn: $config.intervalBells) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Interval bells").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
                        Text("A soft bell at regular intervals (set the spacing in Settings).")
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }
                }
            }
        }
    }

    private var guidanceDescription: String {
        let choice = GuideVoiceChoice(storedValue: UserDefaults.standard.string(forKey: Prefs.guideVoice))
        if let story = ScriptLibrary.story(for: config) {
            if let voice = choice.naturalVoice, let first = story.firstLine, voice.recording(for: first) != nil {
                return "A bedtime story read slowly by \(voice.name), under the sound, then silence as everything fades."
            }
            return "A bedtime story read slowly by your iPhone's built-in voice (recorded voices for stories are still to come), under the sound, then silence as everything fades."
        }
        if let voice = choice.naturalVoice {
            return "Original guidance read by \(voice.name), with silences that lengthen as you settle. Change the voice in Settings."
        }
        return "Original guidance spoken by your iPhone's built-in voice, with silences that lengthen as you settle."
    }

    /// Sleep only: the usual body scan, or one of the bedtime stories.
    @ViewBuilder
    private var storyPicker: some View {
        let stories: [SleepStory] = ScriptLibrary.stories
        if mode == .sleep && !stories.isEmpty {
            Divider().overlay(Theme.stroke)
            Text("What to hear").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
            ChipRow(options: [""] + stories.map { $0.key }, selection: storyKey, tint: mode.tint) { (key: String) -> String in
                key.isEmpty ? "Body scan" : (ScriptLibrary.story(key: key)?.title ?? key)
            }
            if let story = ScriptLibrary.story(for: config) {
                Text("\(story.detail) About ten minutes of story; the sound carries on after it and fades as usual.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    /// "" stands for the usual body scan. A story needs at least 20 minutes to unfold.
    private var storyKey: Binding<String> {
        Binding<String>(
            get: { config.story ?? "" },
            set: { newValue in
                config.story = newValue.isEmpty ? nil : newValue
                if !newValue.isEmpty && config.minutes < 20 { config.minutes = 20 }
            }
        )
    }

    private var musicCard: some View {
        Card {
            SectionLabel(text: "Music")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(mode.musicStyles) { style in
                        Button { config.music = style } label: {
                            Text(style.title)
                                .font(Theme.label(14))
                                .padding(.vertical, 10)
                                .padding(.horizontal, 14)
                                .background(Capsule().fill(config.music == style ? mode.tint.opacity(0.85) : Theme.surfaceStrong))
                                .foregroundStyle(config.music == style ? Color.black.opacity(0.85) : Theme.primaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text(config.music.detail).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            if config.music != .off {
                LabeledSlider(title: "Music level", value: $config.musicLevel,
                              valueText: "\(Int(config.musicLevel * 100))%")
            }
            Divider().overlay(Theme.stroke)
            Text("Beat").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
            ChipRow(options: mode.rhythmStyles, selection: $config.rhythm, tint: mode.tint) { $0.title }
            Text(config.rhythm.detail).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            if config.rhythm != .off {
                LabeledSlider(title: "Beat level", value: $config.rhythmLevel,
                              valueText: "\(Int(config.rhythmLevel * 100))%")
            }
            Divider().overlay(Theme.stroke)
            Text("Chant").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
            ChipRow(options: ChantStyle.allCases, selection: $config.chant, tint: mode.tint) { $0.title }
            Text(config.chant.detail).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            if config.chant != .off {
                LabeledSlider(title: "Chant level", value: $config.chantLevel,
                              valueText: "\(Int(config.chantLevel * 100))%")
            }
        }
    }

    private var durationCard: some View {
        Card {
            HStack {
                SectionLabel(text: "Duration")
                Spacer()
                Text("\(config.minutes) min").font(Theme.label(14)).foregroundStyle(Theme.primaryText)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(mode.durationOptions, id: \.self) { minutes in
                        Button { config.minutes = minutes } label: {
                            HStack(spacing: 3) {
                                if minutes > Rewards.freeMinuteLimit && !model.hasPremiumAccess {
                                    Image(systemName: "lock.fill").font(.system(size: 9))
                                }
                                Text("\(minutes)")
                            }
                                .font(Theme.label(14))
                                .frame(minWidth: 44)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 6)
                                .background(Capsule().fill(config.minutes == minutes ? mode.tint.opacity(0.85) : Theme.surfaceStrong))
                                .foregroundStyle(config.minutes == minutes ? Color.black.opacity(0.85) : Theme.primaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Stepper(value: $config.minutes, in: 1...180) {
                Text("Fine-tune").font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
            }
            if !model.hasPremiumAccess {
                Text(model.ads.rewardedAvailable
                     ? "Free sessions are up to \(Rewards.freeMinuteLimit) min. Longer ones use \(Rewards.sessionCost) credits from short videos, or come with Premium."
                     : "Free sessions are up to \(Rewards.freeMinuteLimit) min. Longer ones come with Premium.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private var soundCard: some View {
        Card {
            SectionLabel(text: "Sound")
            Toggle(isOn: $config.binauralEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Binaural beats").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
                    Text("Needs headphones. Evidence is mixed: treat it as a pleasant tone, not a brain switch.")
                        .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                }
            }
            if config.binauralEnabled {
                ChipRow(options: BeatBand.presets.map { $0.hz }, selection: $config.beatHz, tint: mode.tint) { hz in
                    BeatBand.presets.first { $0.hz == hz }?.name ?? ""
                }
                LabeledSlider(title: "Beat frequency", value: $config.beatHz, range: 1...40, step: 0.5,
                              valueText: String(format: "%.1f Hz · %@", config.beatHz, BeatBand.name(for: config.beatHz)))
                Text(BeatBand.note(for: config.beatHz))
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                Toggle(isOn: $config.beatJourney) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Beat journey").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
                        Text(journeyText)
                            .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
                    }
                }
                LabeledSlider(title: "Carrier tone", value: $config.carrierHz, range: 120...400, step: 5,
                              valueText: "\(Int(config.carrierHz)) Hz")
                LabeledSlider(title: "Tone level", value: $config.toneLevel,
                              valueText: "\(Int(config.toneLevel * 100))%")
            }
            Divider().overlay(Theme.stroke)
            Text("Noise").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
            Picker("Noise", selection: $config.noise) {
                ForEach(NoiseColor.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(config.noise.detail).font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            if config.noise != .off {
                LabeledSlider(title: "Noise level", value: $config.noiseLevel,
                              valueText: "\(Int(config.noiseLevel * 100))%")
            }
        }
    }

    private var journeyText: String {
        switch mode {
        case .sleep:
            return "Starts at a relaxed 10 Hz, sinks to your setting over the first third, then keeps drifting a little lower as you fall asleep."
        case .focus:
            return "Starts at 10 Hz, rises to your setting, then sways gently around it so your brain doesn't tune it out."
        default:
            return "Starts at 10 Hz, sinks to your setting, then rises and falls slowly around it, and comes back up to 10 Hz at the end so you finish clear-headed."
        }
    }

    private var breathCard: some View {
        Card {
            SectionLabel(text: "Breathing pace")
            Picker("Breathing pace", selection: $config.breath) {
                ForEach(BreathPattern.all) { pattern in
                    Text(pattern.name).tag(pattern)
                }
            }
            .pickerStyle(.segmented)
            Text("\(config.breath.shortLabel) seconds · \(String(format: "%.1f", config.breath.breathsPerMinute)) breaths per minute. The orb and any light follow this pace.")
                .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
        }
    }

    private var lightCard: some View {
        Card {
            SectionLabel(text: "Ambient light")
            if SafetyScreening.lightRestricted {
                Label("Light effects are off because of your health & safety check. You can retake it in Settings if your situation changes.", systemImage: "lightbulb.slash")
                    .font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
            } else {
                lightControls
            }
        }
    }

    @ViewBuilder
    private var lightControls: some View {
            Picker("Light", selection: $config.light) {
                ForEach(availableLightOptions) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: config.light) { _, newValue in
                if newValue == .flashlight && !Prefs.hasAcknowledgedPhotosensitivity {
                    showPhotosensitivityWarning = true
                }
            }

            switch config.light {
            case .off:
                Text("Audio only. The screen can lock; sound continues in the background.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            case .screen:
                Text("A dim colour glow on screen that swells slowly with your breath. Keeps the screen on.")
                    .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
            case .flashlight:
                Picker("Pattern", selection: $config.lightPattern) {
                    ForEach(LightPattern.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 6) {
                    Label("Never flashes: at most one slow swell every 5 seconds.", systemImage: "checkmark.shield")
                    Label("Point the light at a wall or ceiling, not at your eyes.", systemImage: "lightbulb")
                    Label("Turns off automatically if the iPhone gets warm, the battery is low, after a time limit, or when you leave the app.", systemImage: "thermometer")
                    Label("Bright white light before bed can delay sleep. Prefer Screen glow for Sleep.", systemImage: "moon")
                }
                .font(Theme.body(12))
                .foregroundStyle(Theme.secondaryText)
                if model.safety.isWarm {
                    Label("Your iPhone is warm, so the flashlight is unavailable right now.", systemImage: "exclamationmark.triangle")
                        .font(Theme.body(12)).foregroundStyle(Theme.warning)
                }
            }
    }

    private var availableLightOptions: [LightOption] {
        TorchController.isSupported ? LightOption.allCases : [.off, .screen]
    }

    private var fadeCard: some View {
        Card {
            SectionLabel(text: "Fade-out")
            LabeledSlider(title: mode == .sleep ? "Fade sound and light before the end" : "Fade before the end",
                          value: $config.fadeMinutes, range: 0...mode.maxFadeMinutes, step: 0.5,
                          valueText: fadeText)
            Text(mode == .sleep
                 ? "Sound and light fade gradually to silence and darkness, then everything stops."
                 : "Sound eases out before a closing bell.")
                .font(Theme.body(12)).foregroundStyle(Theme.tertiaryText)
        }
    }

    private var fadeText: String {
        let effective = min(config.fadeMinutes, Double(config.minutes) / 2)
        if effective <= 0 { return "None" }
        return effective < 1 ? "\(Int(effective * 60)) s" : String(format: "%.1f min", effective)
    }
}

struct PhotosensitivityWarningView: View {
    let onAccept: () -> Void
    let onDecline: () -> Void
    @State private var confirmed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.warning)
                    .padding(.top, 28)
                Text("Photosensitivity warning")
                    .font(Theme.display(30))
                    .foregroundStyle(Theme.primaryText)
                Text("A small percentage of people can have seizures triggered by light patterns, sometimes without any previous history. Stillwave's flashlight effect is designed to stay far below known trigger rates: it changes slowly and smoothly and never flashes or strobes. Even so, please do not use it if any of the following apply:")
                    .font(Theme.body(15))
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(3)
                VStack(alignment: .leading, spacing: 10) {
                    bullet("You have epilepsy or have ever had a seizure.")
                    bullet("You have a family history of epilepsy or photosensitivity.")
                    bullet("You get migraines triggered by light.")
                    bullet("You have a condition or take medication that makes you sensitive to light.")
                    bullet("You are pregnant, or the light would be seen by a child, without first checking with a clinician.")
                }
                Text("Stop immediately and seek medical advice if you notice dizziness, altered vision, eye or muscle twitching, disorientation, or any involuntary movement. Tap End or shake your iPhone to stop.")
                    .font(Theme.body(15))
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(3)

                Button { confirmed.toggle() } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: confirmed ? "checkmark.square.fill" : "square")
                            .font(.system(size: 20))
                            .foregroundStyle(confirmed ? Theme.warning : Theme.secondaryText)
                        Text("I have read this warning, none of the above applies to me, and I'll point the light away from my eyes.")
                            .font(Theme.body(15))
                            .foregroundStyle(Theme.primaryText)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)

                Button("Enable flashlight") { onAccept() }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.warning))
                    .disabled(!confirmed)
                    .opacity(confirmed ? 1 : 0.4)
                Button("Use screen glow instead") { onDecline() }
                    .buttonStyle(GhostButtonStyle())
            }
            .padding(24)
        }
        .background(Theme.background.ignoresSafeArea())
        .interactiveDismissDisabled()
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(Theme.warning).frame(width: 5, height: 5).padding(.top, 7)
            Text(text).font(Theme.body(15)).foregroundStyle(Theme.primaryText)
        }
    }
}

/// A horizontal row of capsule chips for picking one option.
struct ChipRow<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let tint: Color
    let title: (Option) -> String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    Button { selection = option } label: {
                        Text(title(option))
                            .font(Theme.label(14))
                            .padding(.vertical, 10)
                            .padding(.horizontal, 14)
                            .background(Capsule().fill(selection == option ? tint.opacity(0.85) : Theme.surfaceStrong))
                            .foregroundStyle(selection == option ? Color.black.opacity(0.85) : Theme.primaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
