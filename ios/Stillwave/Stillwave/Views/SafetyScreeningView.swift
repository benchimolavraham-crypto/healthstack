import SwiftUI

/// Required health & safety check. Shown after onboarding (and again whenever the Terms
/// version changes); can be retaken from Settings.
struct SafetyScreeningView: View {
    /// Called after the answers are recorded.
    let onComplete: () -> Void

    @State private var isAdult: Bool?
    @State private var answers: [String: Bool] = [:]
    @State private var agreed = false
    @State private var showing: LegalSheet?

    private enum LegalSheet: String, Identifiable {
        case terms, privacy
        var id: String { rawValue }
    }

    private var allAnswered: Bool {
        SafetyScreening.questions.allSatisfy { answers[$0.id] != nil }
    }
    private var lightLocked: Bool { SafetyScreening.restrictsLight(answers) }
    private var mentalHealthYes: Bool { answers["mentalHealth"] == true }
    private var canContinue: Bool { isAdult == true && allAnswered && agreed }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Health & safety check")
                        .font(Theme.display(32))
                        .foregroundStyle(Theme.primaryText)
                    Text("Please answer honestly. Your answers never leave this iPhone. They decide whether light features are safe to offer you.")
                        .font(Theme.body(15))
                        .foregroundStyle(Theme.secondaryText)
                        .lineSpacing(2)
                }
                .padding(.top, 24)

                Card {
                    question("Are you 18 or older?", value: isAdult) { isAdult = $0 }
                    if isAdult == false {
                        Label("Stillwave is only for adults aged 18 and over.", systemImage: "hand.raised")
                            .font(Theme.body(13)).foregroundStyle(Theme.warning)
                    }
                }

                Card {
                    SectionLabel(text: "Health")
                    ForEach(SafetyScreening.questions) { item in
                        question(item.text, value: answers[item.id]) { answers[item.id] = $0 }
                        if item.id != SafetyScreening.questions.last?.id {
                            Divider().overlay(Theme.stroke)
                        }
                    }
                }

                if lightLocked {
                    notice(symbol: "lightbulb.slash", color: Theme.warning,
                           "Light effects (screen glow and flashlight) will be turned off for you. Sound, music and guided sessions are still available. If your situation changes, you can retake this check in Settings.")
                }
                if mentalHealthYes {
                    notice(symbol: "heart.text.square", color: Theme.accent,
                           "Please talk to your health professional before using guided relaxation, and stop any session that makes you feel worse. Stillwave is not a treatment and can't help in a crisis. If you're in danger, call your local emergency number.")
                }

                Card {
                    SectionLabel(text: "Terms")
                    Text("Stillwave is not a medical device or medical advice. Never use it while driving or when you need to stay alert. You use it at your own risk.")
                        .font(Theme.body(13)).foregroundStyle(Theme.secondaryText)
                    HStack(spacing: 16) {
                        Button("Read Terms of Use") { showing = .terms }
                        Button("Read Privacy Policy") { showing = .privacy }
                    }
                    .font(Theme.label(13))
                    .foregroundStyle(Theme.accent)
                    Button { agreed.toggle() } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: agreed ? "checkmark.square.fill" : "square")
                                .font(.system(size: 20))
                                .foregroundStyle(agreed ? Theme.accent : Theme.secondaryText)
                            Text("My answers are true. I have read and agree to the Terms of Use and Privacy Policy, including the health warnings, assumption of risk, release, limitation of liability and arbitration terms.")
                                .font(Theme.body(14))
                                .foregroundStyle(Theme.primaryText)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                }

                Button("Agree and continue") {
                    SafetyScreening.record(answers: answers)
                    onComplete()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canContinue)
                .opacity(canContinue ? 1 : 0.4)
            }
            .padding(20)
            .padding(.bottom, 20)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $showing) { sheet in
            NavigationStack {
                Group {
                    switch sheet {
                    case .terms: LegalDocumentView(title: "Terms of Use", markdown: LegalText.terms)
                    case .privacy: LegalDocumentView(title: "Privacy Policy", markdown: LegalText.privacy)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showing = nil }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private func question(_ text: String, value: Bool?, set: @escaping (Bool) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .font(Theme.body(15))
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                choice("Yes", selected: value == true) { set(true) }
                choice("No", selected: value == false) { set(false) }
            }
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.label(14))
                .frame(minWidth: 64)
                .padding(.vertical, 9)
                .background(Capsule().fill(selected ? Theme.accent.opacity(0.9) : Theme.surfaceStrong))
                .foregroundStyle(selected ? Color.black.opacity(0.85) : Theme.primaryText)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func notice(symbol: String, color: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).font(.system(size: 18))
            Text(text).font(Theme.body(13)).foregroundStyle(Theme.primaryText).lineSpacing(2)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(color.opacity(0.12)))
    }
}
