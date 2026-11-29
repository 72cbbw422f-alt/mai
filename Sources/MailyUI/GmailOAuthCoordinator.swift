#if os(iOS)
import Foundation

/// Coordinates the complete interactive Gmail OAuth code flow on iOS.
@MainActor
public final class GmailOAuthCoordinator {
    private let session: GmailOAuthSession
    private let tokenClient: GmailOAuthTokenClient
    private let credentialManager: GmailCredentialManager

    public init(
        session: GmailOAuthSession? = nil,
        tokenClient: GmailOAuthTokenClient = GmailOAuthTokenClient(),
        credentialManager: GmailCredentialManager = GmailCredentialManager()
    ) {
        self.session = session ?? GmailOAuthSession()
        self.tokenClient = tokenClient
        self.credentialManager = credentialManager
    }

    /// Completes browser authorization, PKCE code exchange, and secure token storage.
    /// The caller must supply a Google OAuth client configuration registered for this app.
    public func connect(configuration: GmailOAuthConfiguration) async throws -> MailProviderAuthorization {
        let transaction = GmailOAuthTransaction()
        let code = try await session.authorize(
            configuration: configuration,
            transaction: transaction
        )
        let tokens = try await tokenClient.exchange(
            authorizationCode: code,
            transaction: transaction,
            configuration: configuration
        )
        try credentialManager.save(tokens, for: .gmail)
        return try await GmailProvider(configuration: configuration, credentialManager: credentialManager).authorize()
    }

    public func disconnect() throws {
        session.cancel()
        try credentialManager.disconnect(account: .gmail)
    }
}
#endif
