import Foundation

/// Coordinates the provider authorization handshake and produces connection
/// metadata only after the provider confirms an account identity.
public struct MailProviderConnectionService {
    public init() {}

    public func connect(
        account: MailAccount,
        using provider: any MailProvider
    ) async throws -> MailAccountConnection {
        guard provider.account == account else {
            throw MailProviderError.invalidAccount
        }
        guard provider.capabilities.supportsAuthorization else {
            throw MailProviderError.unsupportedOperation
        }

        let authorization = try await provider.authorize()
        guard MailAddress.isValidEmailAddress(authorization.emailAddress) else {
            throw MailProviderError.invalidMessage
        }

        return MailAccountConnection(
            account: account,
            emailAddress: authorization.emailAddress,
            status: .connected
        )
    }
}
