import StoreKit
import SwiftUI

/// "Can't afford Premium?" Explains how to ask for a free year. The owner grants it with an
/// App Store offer code, which the person redeems here or in the App Store.
struct HardshipView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var redeemingCode = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Can't afford Premium?")
                        .font(Theme.display(30))
                        .foregroundStyle(Theme.primaryText)

                    Text("Money shouldn't stand between you and a calmer night. Every practice, sound and safety feature is already free, for sessions up to 30 minutes.")
                        .font(Theme.body(15))
                        .foregroundStyle(Theme.secondaryText)

                    Card {
                        Text("Ask for a free year").font(Theme.title(19)).foregroundStyle(Theme.primaryText)
                        Text("If Premium is out of reach right now, send us a short email. You don't need to explain or prove anything. We'll reply with a code for a free year of Premium as soon as we can.")
                            .font(Theme.body(14))
                            .foregroundStyle(Theme.secondaryText)
                        Button("Email us") { sendEmail() }
                            .buttonStyle(PrimaryButtonStyle())
                        Text(SupportContact.email)
                            .font(Theme.body(13))
                            .foregroundStyle(Theme.tertiaryText)
                            .textSelection(.enabled)
                    }

                    Card {
                        Text("Already have a code?").font(Theme.title(19)).foregroundStyle(Theme.primaryText)
                        Text("Redeem it here, or in the App Store under your profile › Redeem Gift Card or Code.")
                            .font(Theme.body(14))
                            .foregroundStyle(Theme.secondaryText)
                        Button("Redeem a code") { redeemingCode = true }
                            .buttonStyle(GhostButtonStyle())
                    }

                    Text("Your email is used only to send your code. Stillwave itself still collects nothing.")
                        .font(Theme.body(12))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .offerCodeRedemption(isPresented: $redeemingCode) { _ in }
        }
    }

    private func sendEmail() {
        let url: URL? = SupportContact.mailURL(
            subject: "Stillwave Premium: free year request",
            body: "Hi, I'd like to use Stillwave Premium but can't afford it right now. Could I have a free year?"
        )
        if let url { openURL(url) }
    }
}
