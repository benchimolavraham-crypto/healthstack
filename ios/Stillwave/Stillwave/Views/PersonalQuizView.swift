import SwiftUI

/// A few quick questions after the health & safety check. Suggests a practice and its
/// starting settings. Everything is stored on this iPhone. Retake it from Settings.
struct PersonalQuizView: View {
    /// First run: offers Skip, and Premium once (skippable) after the result.
    let isFirstRun: Bool
    let onFinish: () -> Void

    @Environment(AppModel.self) private var model
    @State private var step: Int = 0
    @State private var answers: QuizAnswers
    @State private var replaceOwnSettings = false
    @State private var showPaywall = false

    private let questionCount = 4
    private var resultIndex: Int { questionCount }

    init(isFirstRun: Bool, onFinish: @escaping () -> Void) {
        self.isFirstRun = isFirstRun
        self.onFinish = onFinish
        _answers = State(initialValue: PersonalQuiz.savedAnswers())
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch step {
                    case 0: goalStep
                    case 1: timeStep
                    case 2: experienceStep
                    case 3: preferencesStep
                    default: resultView(PersonalQuiz.recommend(answers))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            bottomBar
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showPaywall, onDismiss: onFinish) {
            PaywallView().environment(model).preferredColorScheme(.dark)
        }
    }

    // MARK: Chrome

    private var topBar: some View {
        ZStack {
            if step < resultIndex {
                HStack(spacing: 6) {
                    ForEach(0..<questionCount, id: \.self) { index in
                        Capsule()
                            .fill(index <= step ? Theme.accent : Theme.surfaceStrong)
                            .frame(width: 22, height: 4)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Question \(step + 1) of \(questionCount)")
            }
            HStack {
                if step > 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { step -= 1 }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44, alignment: .leading)
                    }
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityLabel("Back")
                }
                Spacer()
                if isFirstRun && step < resultIndex {
                    Button("Skip") { onFinish() }
                        .font(Theme.label(14))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private var bottomBar: some View {
        if step == 3 {
            Button("See my suggestion") {
                withAnimation(.easeInOut(duration: 0.25)) { step = resultIndex }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        } else if step >= resultIndex {
            Button(isFirstRun ? "Start exploring" : "Save") { finish() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
        }
    }

    // MARK: Questions

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("What would you like help with?", "Pick the one that matters most right now.")
            ForEach(QuizGoal.allCases) { goal in
                optionRow(symbol: goal.symbol, title: goal.title, selected: answers.goal == goal) {
                    answers.goal = goal
                    advance(from: 0)
                }
            }
        }
    }

    private var timeStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("When will you usually listen?", "This shapes the length and how a session ends.")
            ForEach(QuizTime.allCases) { time in
                optionRow(symbol: time.symbol, title: time.title, selected: answers.time == time) {
                    answers.time = time
                    advance(from: 1)
                }
            }
        }
    }

    private var experienceStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("How familiar is meditation?", "There's no wrong answer.")
            ForEach(QuizExperience.allCases) { level in
                optionRow(symbol: level.symbol, title: level.title, selected: answers.experience == level) {
                    answers.experience = level
                    advance(from: 2)
                }
            }
        }
    }

    private var preferencesStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Any preferences?", "Optional. Leave these on Either if you're not sure.")
            Card {
                SectionLabel(text: "Guidance")
                ChipRow(options: QuizVoice.allCases, selection: $answers.voice, tint: Theme.accent) { $0.title }
                Divider().overlay(Theme.stroke)
                SectionLabel(text: "Sound")
                ChipRow(options: QuizSound.allCases, selection: $answers.sound, tint: Theme.accent) { $0.title }
            }
        }
    }

    // MARK: Result

    private func resultView(_ recommendation: QuizRecommendation) -> some View {
        let mode: SessionMode = recommendation.mode
        let config: SessionConfiguration = recommendation.configuration
        let hasOwn: Bool = PersonalQuiz.hasOwnSettings(for: mode)
        return VStack(alignment: .leading, spacing: 18) {
            SectionLabel(text: "Recommended for you")
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: mode.gradient, center: UnitPoint(x: 0.35, y: 0.3),
                                             startRadius: 2, endRadius: 40))
                        .frame(width: 64, height: 64)
                        .shadow(color: mode.tint.opacity(0.45), radius: 16)
                    Image(systemName: mode.symbol)
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(.white.opacity(0.92))
                }
                Text(mode.title)
                    .font(Theme.display(34))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(recommendation.reason)
                .font(Theme.body(16))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Card {
                SectionLabel(text: "Starting settings")
                settingRow("Length", "\(config.minutes) min")
                settingRow("Guidance", config.guided ? "Guide voice" : "Just sound")
                settingRow("Breath", "\(config.breath.name) · \(config.breath.shortLabel)")
                settingRow("Beat", config.rhythm.title)
                settingRow("Chant", config.chant.title)
                settingRow("Music", config.music.title)
                if config.binauralEnabled {
                    settingRow("Binaural tone",
                               String(format: "%.1f Hz · %@", config.beatHz, BeatBand.name(for: config.beatHz)))
                }
            }

            if hasOwn {
                Card {
                    Text("You've already saved your own \(mode.title) settings, so they're kept as they are.")
                        .font(Theme.body(14))
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle(isOn: $replaceOwnSettings) {
                        Text("Use these instead").font(Theme.body(15)).foregroundStyle(Theme.primaryText)
                    }
                    .tint(mode.tint)
                }
            }

            Text("You can change any of this in the session setup, and retake these questions in Settings.")
                .font(Theme.body(13))
                .foregroundStyle(Theme.tertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Pieces

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.display(30))
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(Theme.body(15))
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(.bottom, 8)
    }

    private func optionRow(symbol: String, title: String, selected: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26)
                Text(title)
                    .font(Theme.body(17))
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(selected ? Theme.accent.opacity(0.16) : Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(selected ? Theme.accent.opacity(0.6) : Theme.stroke, lineWidth: selected ? 1 : 0.5)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func settingRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
            Spacer()
            Text(value).font(Theme.label(14)).foregroundStyle(Theme.primaryText)
        }
    }

    /// Moves on after a short pause so the tap is visible; ignores repeat taps.
    private func advance(from current: Int) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard step == current else { return }
            withAnimation(.easeInOut(duration: 0.25)) { step = current + 1 }
        }
    }

    private func finish() {
        let recommendation = PersonalQuiz.recommend(answers)
        PersonalQuiz.apply(recommendation, answers: answers, replaceOwnSettings: replaceOwnSettings)
        let defaults = UserDefaults.standard
        if isFirstRun && !model.store.isPremium && !defaults.bool(forKey: Prefs.quizPaywallShown) {
            // A soft, one-time look at Premium. "Not now" closes it and nothing is locked.
            defaults.set(true, forKey: Prefs.quizPaywallShown)
            showPaywall = true
        } else {
            onFinish()
        }
    }
}

/// Pushed from Settings.
struct RetakeQuizView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PersonalQuizView(isFirstRun: false) { dismiss() }
            .navigationBarTitleDisplayMode(.inline)
    }
}
