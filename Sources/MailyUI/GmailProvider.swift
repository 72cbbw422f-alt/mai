import Foundation

/// Read-capable Gmail provider backed by Gmail REST API and secure token renewal.
/// Sending remains disabled until MIME composition and delivery are implemented.
public struct GmailProvider: MailProvider {
    public let account: MailAccount = .gmail
    public let capabilities = MailProviderCapabilities(
        supportsAuthorization: true,
        supportsFetching: true,
        supportsSending: false,
        supportsServerSideSearch: false,
        supportsUnsubscribe: false
    )

    private let client: GmailAPIClient
    private let credentialManager: GmailCredentialManager
    private let configuration: GmailOAuthConfiguration

    public init(
        configuration: GmailOAuthConfiguration,
        credentialManager: GmailCredentialManager = GmailCredentialManager(),
        session: URLSession = .shared
    ) {
        self.configuration = configuration
        self.credentialManager = credentialManager
        self.client = GmailAPIClient(session: session) {
            try await credentialManager.validAccessToken(configuration: configuration)
        }
    }

    public func authorize() async throws -> MailProviderAuthorization {
        let profile = try await client.profile()
        guard MailAddress.isValidEmailAddress(profile.emailAddress) else {
            throw MailProviderError.invalidAccount
        }
        return MailProviderAuthorization(emailAddress: profile.emailAddress)
    }

    /// Fetches the newest page and resolves each message's full headers and snippet.
    public func fetchMessages() async throws -> [MailMessage] {
        let page = try await client.listMessages(maxResults: 50)
        var messages: [MailMessage] = []
        for reference in page.messages ?? [] {
            let fullMessage = try await client.message(id: reference.id)
            messages.append(GmailMessageMapper.map(fullMessage))
        }
        return messages
    }

    public func send(_ message: MailOutgoingMessage) async throws {
        throw MailProviderError.unsupportedOperation
    }
}
