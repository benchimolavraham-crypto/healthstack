import SwiftUI

struct ScienceView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Evidence")
                            .font(Theme.display(36))
                            .foregroundStyle(Theme.primaryText)
                        Text("What the research supports, what it doesn't, and how that shaped this app.")
                            .font(Theme.body(15))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.top, 24)
                    .padding(.bottom, 6)

                    ForEach(EvidenceLibrary.topics) { topic in
                        EvidenceCard(topic: topic)
                    }

                    Text("This summary is for general information and is not medical advice. Research changes; check the original sources.")
                        .font(Theme.body(12))
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct EvidenceCard: View {
    let topic: EvidenceTopic
    @State private var expanded = false

    var body: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(topic.title)
                    .font(Theme.title(19))
                    .foregroundStyle(Theme.primaryText)
                Spacer(minLength: 8)
                Chip(text: topic.level.title, color: topic.level.color)
            }
            Text(topic.summary)
                .font(Theme.body(14))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(2)
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: "In Stillwave")
                Text(topic.inApp)
                    .font(Theme.body(14))
                    .foregroundStyle(Theme.primaryText.opacity(0.8))
                    .lineSpacing(2)
            }
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(topic.references, id: \.self) { reference in
                        Text(reference)
                            .font(Theme.body(12))
                            .foregroundStyle(Theme.tertiaryText)
                            .textSelection(.enabled)
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("Sources").font(Theme.label(12)).foregroundStyle(Theme.secondaryText)
            }
        }
    }
}
