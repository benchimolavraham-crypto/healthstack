import SwiftUI

/// Renders the bundled Terms / Privacy markdown (headings, bullets, paragraphs, inline bold).
struct LegalDocumentView: View {
    let title: String
    let markdown: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    view(for: block)
                }
            }
            .padding(20)
            .textSelection(.enabled)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private enum Block {
        case heading(String), subheading(String), bullet(String), paragraph(String)
    }

    private var blocks: [Block] {
        markdown.components(separatedBy: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { return nil }
            if line.hasPrefix("## ") { return .subheading(String(line.dropFirst(3))) }
            if line.hasPrefix("# ") { return .heading(String(line.dropFirst(2))) }
            if line.hasPrefix("- ") { return .bullet(String(line.dropFirst(2))) }
            return .paragraph(line)
        }
    }

    private func inline(_ text: String) -> Text {
        if let attributed = try? AttributedString(markdown: text) { return Text(attributed) }
        return Text(text)
    }

    @ViewBuilder
    private func view(for block: Block) -> some View {
        switch block {
        case .heading(let text):
            Text(text).font(Theme.display(28)).foregroundStyle(Theme.primaryText)
        case .subheading(let text):
            Text(text).font(Theme.title(19)).foregroundStyle(Theme.primaryText).padding(.top, 10)
        case .bullet(let text):
            HStack(alignment: .top, spacing: 8) {
                Text("•").foregroundStyle(Theme.tertiaryText)
                inline(text).font(Theme.body(14)).foregroundStyle(Theme.secondaryText)
            }
        case .paragraph(let text):
            inline(text).font(Theme.body(14)).foregroundStyle(Theme.secondaryText).lineSpacing(2)
        }
    }
}
