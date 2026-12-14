import SwiftUI

/// Pick a pattern and a length, then start.
@MainActor
struct WatchSetupView: View {
    @Environment(BreathingSession.self) private var session
    @AppStorage("watch.patternName") private var patternName: String = BreathPattern.relaxed.name
    @AppStorage("watch.minutes") private var minutes: Int = 3

    var body: some View {
        @Bindable var bindable = session

        List {
            Section {
                ForEach(BreathPattern.all) { pattern in
                    patternRow(pattern)
                }
            } header: {
                Text("Pattern")
            }

            Section {
                Stepper(value: $minutes, in: BreathingSession.minuteRange) {
                    Text("\(minutes) min")
                        .monospacedDigit()
                }
            } header: {
                Text("Length")
            }

            Section {
                Button {
                    session.start(pattern: BreathPattern.named(patternName), minutes: minutes)
                } label: {
                    Label("Start", systemImage: "play.fill")
                }
                .listItemTint(Color.accentColor)
            } footer: {
                Text("Breathe gently, through your nose if it's comfortable. If you feel light-headed, stop and breathe normally.")
            }
        }
        .navigationTitle("Breathe")
        .fullScreenCover(isPresented: $bindable.isPresented, onDismiss: { endIfNeeded() }) {
            BreathingView()
                .environment(session)
        }
    }

    private func patternRow(_ pattern: BreathPattern) -> some View {
        Button {
            patternName = pattern.name
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pattern.name)
                    Text(pattern.shortLabel)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if pattern.name == patternName {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .accessibilityAddTraits(pattern.name == patternName ? .isSelected : [])
    }

    /// If the cover closes some other way than Done, make sure the session is wound down.
    private func endIfNeeded() {
        if session.stage != .idle {
            session.dismiss()
        }
    }
}
