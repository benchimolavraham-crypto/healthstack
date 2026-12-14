import Foundation

/// The one place the support email address lives. Replace the placeholder before release.
enum SupportContact {
    /// TODO before release: your real support address.
    static let email = "support@example.com"

    /// A mailto: link with a subject and body filled in. Nil only if the address is malformed.
    static func mailURL(subject: String, body: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }
}
