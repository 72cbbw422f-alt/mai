import Foundation

/// Lifecycle states for a mailbox provider connection.
/// These values describe app state only; they do not perform authentication.
public enum MailConnectionStatus: String, CaseIterable, Codable, Identifiable {
    case notConfigured
    case disconnected
    case awaitingAuthorization
    case connected
    case needsReauthentication
    case unavailable

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .notConfigured: "Not configured"
        case .disconnected: "Not connected"
        case .awaitingAuthorization: "Waiting for authorization"
        case .connected: "Connected"
        case .needsReauthentication: "Reconnect required"
        case .unavailable: "Temporarily unavailable"
        }
    }

    public var canSync: Bool { self == .connected }
}

/// Provider-neutral account metadata. Credentials and OAuth tokens must never be stored here.
public struct MailAccountConnection: Equatable, Codable, Identifiable {
    public let account: MailAccount
    public var emailAddress: String?
    public var status: MailConnectionStatus
    public var lastSuccessfulSync: Date?

    public var id: String { account.rawValue }

    public init(
        account: MailAccount,
        emailAddress: String? = nil,
        status: MailConnectionStatus = .notConfigured,
        lastSuccessfulSync: Date? = nil
    ) {
        self.account = account
        self.emailAddress = emailAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.status = status
        self.lastSuccessfulSync = lastSuccessfulSync
    }

    /// A configured reply identity is not proof of an authenticated provider connection.
    public var hasValidReplyIdentity: Bool {
        guard let emailAddress else { return false }
        return MailAddress.isValidEmailAddress(emailAddress)
    }
}

/// A stable, token-free snapshot of the accounts shown in Maily settings.
public struct MailAccountConnectionStore: Equatable, Codable {
    public private(set) var accounts: [MailAccountConnection]

    public init(accounts: [MailAccountConnection] = MailAccount.allCases.map {
        MailAccountConnection(account: $0)
    }) {
        self.accounts = MailAccount.allCases.map { account in
            accounts.first(where: { $0.account == account })
                ?? MailAccountConnection(account: account)
        }
    }

    public func connection(for account: MailAccount) -> MailAccountConnection {
        accounts.first(where: { $0.account == account })
            ?? MailAccountConnection(account: account)
    }

    public mutating func update(_ connection: MailAccountConnection) {
        guard let index = accounts.firstIndex(where: { $0.account == connection.account }) else {
            accounts.append(connection)
            return
        }
        accounts[index] = connection
    }
}
