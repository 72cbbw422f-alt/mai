import CryptoKit
import Foundation

public struct GmailOAuthTransaction: Equatable {
    public let state: String
    public let codeVerifier: String
    public let codeChallenge: String

    public init() {
        let verifier = Self.randomURLSafeString(byteCount: 32)
        self.codeVerifier = verifier
        self.codeChallenge = Self.base64URL(SHA256.hash(data: Data(verifier.utf8)))
        self.state = Self.randomURLSafeString(byteCount: 32)
    }

    /// Validates the redirect target and anti-CSRF state before exposing an authorization code.
    public func authorizationCode(from callbackURL: URL, expectedRedirectURI: URL) throws -> String {
        guard Self.sameRedirect(callbackURL, expectedRedirectURI) else {
            throw GmailOAuthError.redirectMismatch
        }

        let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)
        let items = components?.queryItems ?? []

        if let providerError = items.first(where: { $0.name == "error" })?.value {
            if providerError == "access_denied" {
                throw GmailOAuthError.accessDenied
            }
            throw GmailOAuthError.providerRejected(providerError)
        }

        guard let returnedState = items.first(where: { $0.name == "state" })?.value,
              returnedState == state else {
            throw GmailOAuthError.stateMismatch
        }
        guard let code = items.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else {
            throw GmailOAuthError.missingAuthorizationCode
        }
        return code
    }

    private static func sameRedirect(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let left = URLComponents(url: lhs, resolvingAgainstBaseURL: false),
              let right = URLComponents(url: rhs, resolvingAgainstBaseURL: false) else {
            return false
        }
        return left.scheme?.lowercased() == right.scheme?.lowercased()
            && left.host?.lowercased() == right.host?.lowercased()
            && left.port == right.port
            && left.path == right.path
    }

    private static func randomURLSafeString(byteCount: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return base64URL(Data(bytes))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func base64URL<H: Sequence>(_ digest: H) -> String where H.Element == UInt8 {
        base64URL(Data(digest))
    }
}

public enum GmailOAuthError: Error, Equatable {
    case redirectMismatch
    case stateMismatch
    case missingAuthorizationCode
    case accessDenied
    case providerRejected(String)
    case invalidTokenResponse
    case tokenExchangeFailed(Int)
}

public struct GmailOAuthTokenResponse: Decodable, Equatable {
    public let accessToken: String
    public let expiresIn: Int
    public let refreshToken: String?
    public let tokenType: String
    public let scope: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case scope
    }
}

public struct GmailOAuthTokenClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Exchanges the one-time authorization code using the original PKCE verifier.
    /// Google native-app OAuth does not require embedding a client secret.
    public func exchange(
        authorizationCode: String,
        transaction: GmailOAuthTransaction,
        configuration: GmailOAuthConfiguration
    ) async throws -> GmailOAuthTokenResponse {
        guard configuration.isConfigured, !authorizationCode.isEmpty else {
            throw MailProviderError.invalidAccount
        }

        var request = URLRequest(url: GmailOAuthConfiguration.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "code", value: authorizationCode),
            URLQueryItem(name: "code_verifier", value: transaction.codeVerifier),
            URLQueryItem(name: "redirect_uri", value: configuration.redirectURI.absoluteString),
            URLQueryItem(name: "grant_type", value: "authorization_code")
        ]
        request.httpBody = body.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GmailOAuthError.invalidTokenResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GmailOAuthError.tokenExchangeFailed(http.statusCode)
        }

        let decoder = JSONDecoder()
        guard let token = try? decoder.decode(GmailOAuthTokenResponse.self, from: data),
              !token.accessToken.isEmpty,
              token.expiresIn > 0 else {
            throw GmailOAuthError.invalidTokenResponse
        }
        return token
    }

    /// Renews an access token with the refresh token stored in Keychain.
    public func refresh(
        refreshToken: String,
        configuration: GmailOAuthConfiguration
    ) async throws -> GmailOAuthTokenResponse {
        guard configuration.isConfigured, !refreshToken.isEmpty else {
            throw MailProviderError.authorizationRequired
        }

        var request = URLRequest(url: GmailOAuthConfiguration.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "refresh_token", value: refreshToken),
            URLQueryItem(name: "grant_type", value: "refresh_token")
        ]
        request.httpBody = body.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GmailOAuthError.invalidTokenResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GmailOAuthError.tokenExchangeFailed(http.statusCode)
        }

        guard let token = try? JSONDecoder().decode(GmailOAuthTokenResponse.self, from: data),
              !token.accessToken.isEmpty,
              token.expiresIn > 0 else {
            throw GmailOAuthError.invalidTokenResponse
        }
        return token
    }
}
