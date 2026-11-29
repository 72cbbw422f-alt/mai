import Foundation

/// Persists Gmail OAuth credentials in the injected secure credential store.
public struct GmailCredentialManager {
    private let store: any MailCredentialStoring
    private let tokenClient: GmailOAuthTokenClient
    private let now: () -> Date

    public init(
        store: any MailCredentialStoring = KeychainMailCredentialStore(),
        tokenClient: GmailOAuthTokenClient = GmailOAuthTokenClient(),
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.tokenClient = tokenClient
        self.now = now
    }

    public func save(
        _ response: GmailOAuthTokenResponse,
        for account: MailAccount = .gmail
    ) throws {
        guard account == .gmail, response.expiresIn > 0, !response.accessToken.isEmpty else {
            throw MailProviderError.invalidAccount
        }

        try store.save(response.accessToken, for: account, kind: .accessToken)
        if let refreshToken = response.refreshToken, !refreshToken.isEmpty {
            try store.save(refreshToken, for: account, kind: .refreshToken)
        }
        let expiry = now().addingTimeInterval(TimeInterval(response.expiresIn))
        try store.save(String(expiry.timeIntervalSince1970), for: account, kind: .accessTokenExpiresAt)
    }

    public func hasRefreshToken(for account: MailAccount = .gmail) -> Bool {
        guard account == .gmail else { return false }
        do {
            return try store.read(for: account, kind: .refreshToken)?.isEmpty == false
        } catch {
            return false
        }
    }

    /// Reports whether this device can make an authenticated request now,
    /// either with a still-valid access token or a refresh token.
    public func hasCredentials(for account: MailAccount = .gmail) -> Bool {
        guard account == .gmail else { return false }
        do {
            if let refreshToken = try store.read(for: account, kind: .refreshToken),
               !refreshToken.isEmpty {
                return true
            }
            guard let accessToken = try store.read(for: account, kind: .accessToken),
                  !accessToken.isEmpty,
                  let expiryString = try store.read(for: account, kind: .accessTokenExpiresAt),
                  let expiry = TimeInterval(expiryString) else {
                return false
            }
            return Date(timeIntervalSince1970: expiry).timeIntervalSince(now()) > 0
        } catch {
            return false
        }
    }

    /// Returns a still-valid token, or refreshes it before returning.
    public func validAccessToken(
        configuration: GmailOAuthConfiguration,
        for account: MailAccount = .gmail,
        refreshLeeway: TimeInterval = 60
    ) async throws -> String {
        guard account == .gmail else { throw MailProviderError.invalidAccount }

        let accessToken = try store.read(for: account, kind: .accessToken)
        let expiryString = try store.read(for: account, kind: .accessTokenExpiresAt)
        if let accessToken,
           let expiryString,
           let expiry = TimeInterval(expiryString),
           Date(timeIntervalSince1970: expiry).timeIntervalSince(now()) > refreshLeeway {
            return accessToken
        }

        guard let refreshToken = try store.read(for: account, kind: .refreshToken) else {
            throw MailProviderError.authorizationRequired
        }

        let refreshed = try await tokenClient.refresh(
            refreshToken: refreshToken,
            configuration: configuration
        )
        try save(refreshed, for: account)
        return refreshed.accessToken
    }

    public func disconnect(account: MailAccount = .gmail) throws {
        for kind in MailCredentialKind.allCases {
            try store.delete(for: account, kind: kind)
        }
    }
}
