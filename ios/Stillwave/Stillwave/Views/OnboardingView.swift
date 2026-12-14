import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void
    @State private var page = 0
    @State private var acknowledged = false

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                welcome.tag(0)
                honesty.tag(1)
                safety.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            VStack(spacing: 12) {
                if page < 2 {
                    Button("Continue") { withAnimation { page += 1 } }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button("Begin") { onFinish() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!acknowledged)
                        .opacity(acknowledged ? 1 : 0.4)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var welcome: some View {
        VStack(spacing: 28) {
            Spacer()
            BreathingOrb(colors: SessionMode.meditate.gradient, level: 0.6)
                .frame(height: 260)
            VStack(spacing: 14) {
                Text("Stillwave")
                    .font(Theme.display(44))
                    .foregroundStyle(Theme.primaryText)
                Text("Meditation, relaxation and sleep.\nEverything is generated on your iPhone.\nNo accounts, no tracking, no internet.")
                    .font(Theme.body(16))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(4)
            }
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var honesty: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Honest about the science")
                    .font(Theme.display(32))
                    .foregroundStyle(Theme.primaryText)
                    .padding(.top, 48)
                point("checkmark.seal", "Well supported",
                      "Meditation programmes and slow, paced breathing show small-to-moderate benefits for stress and anxiety in controlled trials.")
                point("questionmark.circle", "Mixed evidence",
                      "Binaural beats and background noise are offered because many people find them pleasant. The research on their effects is inconsistent.")
                point("xmark.octagon", "Not included",
                      "Stroboscopic flicker (the core of some light-based apps) is not implemented. Its benefits are unproven and it overlaps the frequencies that can trigger seizures.")
                Text("See the Evidence tab for sources.")
                    .font(Theme.body(14))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 28)
        }
    }

    private var safety: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Before you start")
                    .font(Theme.display(32))
                    .foregroundStyle(Theme.primaryText)
                    .padding(.top, 48)
                point("cross.case", "Not a medical device",
                      "Stillwave is for relaxation. It doesn't diagnose or treat any condition. If you have a sleep, mental-health or neurological condition, speak to a clinician.")
                point("car", "Never while driving",
                      "Don't use sessions while driving, operating machinery, or anywhere you need to stay alert.")
                point("flashlight.on.fill", "Light & photosensitivity",
                      "Light effects are slow and never flash, but don't use them if you have epilepsy, a history of seizures, or light-triggered migraines.")
                point("ear", "Protect your hearing",
                      "Keep the volume low and comfortable, especially when listening for long periods or falling asleep with headphones.")
                point("stop.circle", "Stop at any time",
                      "Tap End, or shake your iPhone, to stop sound and light immediately.")

                Button {
                    acknowledged.toggle()
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: acknowledged ? "checkmark.square.fill" : "square")
                            .font(.system(size: 20))
                            .foregroundStyle(acknowledged ? Theme.accent : Theme.secondaryText)
                        Text("I understand and will use Stillwave responsibly.")
                            .font(Theme.body(15))
                            .foregroundStyle(Theme.primaryText)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 40)
        }
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(Theme.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.label(15)).foregroundStyle(Theme.primaryText)
                Text(text).font(Theme.body(14)).foregroundStyle(Theme.secondaryText).lineSpacing(2)
            }
        }
    }
}
