import Foundation

/// Google OAuth endpoints and least-surprise Gmail scopes used by Maily.
/// The client ID and redirect URI must be supplied by the app's own
/// registered Google Cloud OAuth client; no client secret belongs in an iOS app.
public struct GmailOAuthConfiguration: Equatable {
    public static let authorizationEndpoint = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    public static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!

    public static let defaultScopes = [
        "openid",
        "email",
        "https://www.googleapis.com/auth/gmail.readonly",
        "https://www.googleapis.com/auth/gmail.send",
        "https://www.googleapis.com/auth/gmail.modify"
    ]

    public let clientID: String
    public let redirectURI: URL
    public let scopes: [String]

    public init(clientID: String, redirectURI: URL, scopes: [String] = GmailOAuthConfiguration.defaultScopes) {
        self.clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.redirectURI = redirectURI
        var seenScopes = Set<String>()
        self.scopes = scopes.filter { seenScopes.insert($0).inserted }
    }

    public var isConfigured: Bool {
        !clientID.isEmpty && redirectURI.scheme != nil && !redirectURI.absoluteString.isEmpty
    }

    /// Builds the authorization URL for the system browser / ASWebAuthenticationSession.
    /// The caller must generate and validate state and a PKCE S256 challenge.
    public func authorizationURL(state: String, codeChallenge: String) throws -> URL {
        guard isConfigured, !state.isEmpty, !codeChallenge.isEmpty else {
            throw MailProviderError.invalidAccount
        }

        var components = URLComponents(url: Self.authorizationEndpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "include_granted_scopes", value: "true")
        ]

        guard let url = components?.url else {
            throw MailProviderError.invalidAccount
        }
        return url
    }
}
