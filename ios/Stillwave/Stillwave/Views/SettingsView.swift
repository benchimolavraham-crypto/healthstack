import AVFoundation
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @AppStorage(Prefs.voiceIdentifier) private var voiceIdentifier = ""
    @AppStorage(Prefs.guideVoice) private var guideVoice = GuideVoiceChoice(storedValue: nil).storedValue
    @AppStorage(Prefs.speechRate) private var speechRate = Prefs.defaultSpeechRate
    @AppStorage(Prefs.showCaptions) private var showCaptions = true
    @AppStorage(Prefs.shakeToStop) private var shakeToStop = true
    @AppStorage(Prefs.torchMaxLevel) private var torchMaxLevel = Prefs.defaultTorchMaxLevel
    @AppStorage(Prefs.torchAutoOffMinutes) private var torchAutoOffMinutes = Prefs.defaultTorchAutoOffMinutes
    @AppStorage(Prefs.bellIntervalMinutes) private var bellIntervalMinutes = Prefs.defaultBellIntervalMinutes
    @AppStorage(Prefs.photosensitivityAckVersion) private var ackVersion = 0
    @AppStorage(GentleWake.enabledKey) private var wakeEnabled = false

    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var preview = GuideVoice()
    @State private var recordedPreview: AVAudioPlayer?
    @State private var confirmClearHistory = false
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            Form {
                premiumSection
                voiceSection
                safetySection
                sessionSection
                ReminderSettingsSection()
                HealthSettingsSection()
                SystemSettingsSection()
                dataSection
                legalSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Settings")
        }
        .onAppear {
            if voices.isEmpty { voices = GuideVoice.englishVoices() }
        }
        .task { await model.store.refreshEntitlements() }
        .sheet(isPresented: $showPaywall) {
            PaywallView().environment(model).preferredColorScheme(.dark)
        }
        .onChange(of: guideVoice) { old, new in
            // Premium voices need Premium, or credits per session where rewarded videos exist.
            if let voice = GuideVoiceChoice(storedValue: new).naturalVoice, voice.isPremium,
               !model.hasPremiumAccess, !model.ads.rewardedAvailable {
                guideVoice = old
                showPaywall = true
            }
        }
        .confirmationDialog("Delete all practice history?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
            Button("Delete history", role: .destructive) { model.history.clear() }
        }
    }

    private var premiumSection: some View {
        Section {
            if model.store.isPremium {
                Label("Premium is active. Thank you!", systemImage: "checkmark.seal")
                if let trialEnd = model.store.trialEndsAt {
                    LabeledContent(trialLabel, value: trialEnd.formatted(date: .abbreviated, time: .shortened))
                }
            } else {
                Button("Get Premium: no ads, every voice") { showPaywall = true }
            }
            Button("Restore purchases") { Task { await model.store.restore() } }
            if model.store.activeSubscriptionID != nil {
                Button("Manage or cancel subscription") { Task { await model.store.showManageSubscriptions() } }
            }
            if !model.store.isPremium {
                LabeledContent("Credits", value: "\(model.rewards.credits)")
                if model.rewards.passActive, let expiry = model.rewards.passExpiry {
                    LabeledContent("Day pass until", value: expiry.formatted(date: .abbreviated, time: .shortened))
                }
            }
            #if DEBUG
            Button("Add 10 test credits") { model.rewards.debugAddCredits(10) }
            Button("Start thank-you offer") { model.rewards.debugTriggerThanksOffer() }
            Toggle("Owner unlock (personal builds only)", isOn: Binding(
                get: { UserDefaults.standard.bool(forKey: Store.ownerUnlockKey) },
                set: { model.store.setOwnerUnlock($0) }
            ))
            #endif
        } header: {
            Text("Stillwave Premium")
        } footer: {
            #if DEBUG
            Text("Owner unlock exists only in builds you install from Xcode, so you get Premium on your own phone. It is compiled out of App Store builds.")
            #else
            Text("Purchases are handled by Apple. Stillwave never sees your payment details.")
            #endif
        }
    }

    private var trialLabel: String {
        model.store.trialWillRenew ? "Free trial ends" : "Trial ends, won't renew"
    }

    private var usesSystemVoice: Bool { GuideVoiceChoice(storedValue: guideVoice) == .system }

    private var voiceSection: some View {
        Section {
            if !VoiceCatalog.voices.isEmpty {
                Picker("Guide", selection: $guideVoice) {
                    ForEach(VoiceCatalog.voices) { voice in
                        Text("\(voice.name) · \(voice.detail)\(voice.isPremium && !model.hasPremiumAccess ? " · Premium" : "")")
                            .tag(GuideVoiceChoice.natural(voice.key).storedValue)
                    }
                    Text("iPhone voice").tag(GuideVoiceChoice.system.storedValue)
                }
                if let voice = GuideVoiceChoice(storedValue: guideVoice).naturalVoice, voice.isPremium, !model.hasPremiumAccess {
                    Text("\(voice.name) is a Premium voice. Each session with \(voice.name) uses \(Rewards.sessionCost) credits, or get Premium for every session.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if usesSystemVoice {
                Picker("iPhone voice", selection: $voiceIdentifier) {
                    Text("Automatic").tag("")
                    ForEach(voices, id: \.identifier) { voice in
                        Text("\(voice.name) · \(voice.language) · \(voice.quality.label)").tag(voice.identifier)
                    }
                }
                VStack(alignment: .leading) {
                    Text("Speaking pace: \(Int(speechRate * 100))%")
                    Slider(value: $speechRate, in: 0.6...1.1, step: 0.05)
                }
            }
            Toggle("Show guidance text on screen", isOn: $showCaptions)
            Button("Preview voice") { previewVoice() }
        } header: {
            Text("Guide voice")
        } footer: {
            if usesSystemVoice {
                Text("Automatic picks the best installed English voice. For a more natural iPhone voice, download an Enhanced or Premium English voice in iOS Settings › Accessibility › Spoken Content › Voices. It's free and works offline.")
            } else {
                Text("Recorded voices are generated offline with Kokoro, an open-source neural voice model, and are stored in the app. Any line without a recording is read by the iPhone voice instead.")
            }
        }
    }

    private var safetySection: some View {
        Section {
            Toggle("Shake iPhone to stop", isOn: $shakeToStop)
            VStack(alignment: .leading) {
                Text("Flashlight brightness limit: \(Int(torchMaxLevel * 100))%")
                Slider(value: $torchMaxLevel, in: 0.05...Double(LightSafety.absoluteMaxTorchLevel), step: 0.05)
            }
            VStack(alignment: .leading) {
                Text("Flashlight auto-off after \(Int(torchAutoOffMinutes)) min")
                Slider(value: $torchAutoOffMinutes, in: 5...LightSafety.maxContinuousTorchMinutes, step: 1)
            }
            LabeledContent("Device temperature", value: model.safety.thermalDescription)
            if ackVersion > 0 {
                Button("Show photosensitivity warning again") { ackVersion = 0 }
            }
            NavigationLink("Safety information") { SafetyInfoView() }
        } header: {
            Text("Safety")
        } footer: {
            Text("The flashlight never flashes or strobes, is capped at \(Int(LightSafety.absoluteMaxTorchLevel * 100))% brightness, and turns off automatically when the iPhone is warm, the battery is below \(Int(LightSafety.lowBatteryCutoff * 100))%, the app leaves the screen, or the time limit is reached.")
        }
    }

    private var sessionSection: some View {
        Section("Sessions") {
            Stepper(value: $bellIntervalMinutes, in: 1...30, step: 1) {
                Text("Interval bell every \(Int(bellIntervalMinutes)) min")
            }
            NavigationLink { GentleWakeSettingsView() } label: {
                LabeledContent("Wake me gently (Sleep)", value: wakeEnabled ? "On" : "Off")
            }
            NavigationLink("Retake quiz") { RetakeQuizView() }
        }
    }

    private var dataSection: some View {
        Section {
            NavigationLink { HistoryView() } label: {
                LabeledContent("Sessions logged", value: "\(model.history.records.count)")
            }
            Button("Delete practice history", role: .destructive) { confirmClearHistory = true }
        } header: {
            Text("Your data")
        } footer: {
            Text("Everything stays on this iPhone. Stillwave has no accounts, analytics, advertising or network code.")
        }
    }

    private var legalSection: some View {
        Section {
            NavigationLink("Retake health & safety check") { RetakeScreeningView() }
            NavigationLink("Terms of Use") { LegalDocumentView(title: "Terms of Use", markdown: LegalText.terms) }
            NavigationLink("Privacy Policy") { LegalDocumentView(title: "Privacy Policy", markdown: LegalText.privacy) }
            if let date = SafetyScreening.acceptedAt {
                LabeledContent("Terms accepted", value: date.formatted(date: .abbreviated, time: .omitted))
            }
        } header: {
            Text("Health & legal")
        } footer: {
            Text(SafetyScreening.lightRestricted
                 ? "Light effects are off because of your health & safety answers."
                 : "Your answers are stored only on this iPhone.")
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
            NavigationLink("Credits & licences") { CreditsView() }
            Text("Stillwave is a personal relaxation tool, not a medical device.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func previewVoice() {
        guard !model.session.isActive else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        preview.stop()
        recordedPreview?.stop()
        if let voice = GuideVoiceChoice(storedValue: guideVoice).naturalVoice,
           let line = ScriptLibrary.firstLine(for: .meditate),
           let recording = voice.recording(for: line),
           let player = try? AVAudioPlayer(contentsOf: recording.url) {
            recordedPreview = player
            player.play()
            return
        }
        preview.voiceIdentifier = voiceIdentifier.isEmpty ? nil : voiceIdentifier
        preview.rateMultiplier = Float(speechRate)
        preview.speak("Take a slow breath in... and let it go. This is how your guide will sound.", volume: 0.9)
    }
}

struct SafetyInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                block("Emergency stop", "Tap End at the bottom of the session screen, or shake your iPhone. Light switches off first, then sound fades out in about a third of a second. The lock screen's pause and stop controls also work. Sessions pause automatically if headphones are unplugged or a call comes in.")
                block("Light", "The flashlight effect is capped in brightness, changes no faster than one smooth swell every 5 seconds, and never switches abruptly on and off. iOS can also disable the torch when the device is hot. Don't use light effects if you have epilepsy, a history of seizures, or light-sensitive migraines. Point the light at a wall or ceiling.")
                block("Heat & battery", "The torch turns off at the 'serious' thermal state and is limited to half brightness at 'fair'. It also turns off below 15% battery unless charging, and after your chosen time limit (maximum 30 minutes).")
                block("Hearing", "Long listening at high volume can damage hearing. Keep sounds quiet, below conversation level, especially when falling asleep with headphones. Sleep sessions fade to silence and then stop, unless you turn on Wake me gently's soft sound, which stays very quiet until the sunrise.")
                block("Mental health", "Meditation can sometimes bring up difficult feelings. That's common and usually passes, but if practice makes you feel worse, stop and consider talking to a professional. If you are in crisis, contact local emergency services.")
                block("Not medical advice", "Stillwave doesn't diagnose, treat or prevent any condition. Binaural beats, noise and light are offered for comfort and relaxation, not as treatments.")
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Safety")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func block(_ title: String, _ text: String) -> some View {
        Card {
            Text(title).font(Theme.title(19)).foregroundStyle(Theme.primaryText)
            Text(text).font(Theme.body(14)).foregroundStyle(Theme.secondaryText).lineSpacing(2)
        }
    }
}

private struct RetakeScreeningView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SafetyScreeningView { dismiss() }
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CreditsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Guide voices are synthetic; none is a recording or copy of a real person. They were generated offline with Kokoro-82M by hexgrad (Apache License 2.0), using the misaki phonemizer (Apache 2.0) and espeak-ng (GPL-3.0, used only as a separate build tool, not included in the app).")
                Text("Tara was generated with Orpheus TTS by Canopy Labs, decoded with SNAC (MIT). Built with Llama: Orpheus is fine-tuned from Meta Llama 3.2, licensed under the Llama 3.2 Community License, Copyright © Meta Platforms, Inc. All Rights Reserved.")
                Text("Charlotte and Iris were generated with Ming-3.0-tts by inclusionAI (MIT License).")
                Text("Maya and Sohee were generated with Qwen3-TTS by the Qwen team, Alibaba Cloud (Apache License 2.0).")
                Text("Hazel was generated with Chatterbox by Resemble AI (MIT License). Its audio carries Resemble's inaudible Perth watermark, which marks it as AI-generated.")
                Text("All music, tones, noise and bells are generated in real time by Stillwave's own code. All guided scripts are original.")
                Text("Stillwave is not affiliated with, endorsed by or connected to any other meditation or light app.")
            }
            .font(Theme.body(14))
            .foregroundStyle(Theme.secondaryText)
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Credits & licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
