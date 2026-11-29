import Foundation

/// A provider authorization result. The provider implementation is responsible
/// for storing credentials securely; this value contains no access token.
public struct MailProviderAuthorization: Equatable {
    public let emailAddress: String

    public init(emailAddress: String) {
        self.emailAddress = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A provider-neutral message payload for future send and reply integrations.
public struct MailOutgoingMessage: Equatable {
    public let account: MailAccount
    public var to: [MailAddress]
    public var cc: [MailAddress]
    public var subject: String
    public var body: String
    public var inReplyToThreadID: String?
    public var inReplyToMessageID: String?

    public init(
        account: MailAccount,
        to: [MailAddress],
        cc: [MailAddress] = [],
        subject: String,
        body: String,
        inReplyToThreadID: String? = nil,
        inReplyToMessageID: String? = nil
    ) {
        self.account = account
        self.to = to
        self.cc = cc
        self.subject = subject
        self.body = body
        self.inReplyToThreadID = inReplyToThreadID
        self.inReplyToMessageID = inReplyToMessageID
    }

    public var hasRecipients: Bool {
        !(to + cc).isEmpty
    }
}

/// Capabilities exposed by a concrete provider adapter.
/// These are declarations, not proof that a capability is currently available.
public struct MailProviderCapabilities: Equatable, Sendable {
    public var supportsAuthorization: Bool
    public var supportsFetching: Bool
    public var supportsSending: Bool
    public var supportsServerSideSearch: Bool
    public var supportsUnsubscribe: Bool

    public init(
        supportsAuthorization: Bool,
        supportsFetching: Bool,
        supportsSending: Bool,
        supportsServerSideSearch: Bool = false,
        supportsUnsubscribe: Bool = false
    ) {
        self.supportsAuthorization = supportsAuthorization
        self.supportsFetching = supportsFetching
        self.supportsSending = supportsSending
        self.supportsServerSideSearch = supportsServerSideSearch
        self.supportsUnsubscribe = supportsUnsubscribe
    }
}

public enum MailProviderError: Error, Equatable {
    case unsupportedOperation
    case authorizationCancelled
    case authorizationRequired
    case invalidAccount
    case invalidMessage
    case temporaryFailure
}

/// Contract implemented by each real mailbox adapter.
/// No provider is connected until a concrete adapter completes authorization.
public protocol MailProvider {
    var account: MailAccount { get }
    var capabilities: MailProviderCapabilities { get }

    func authorize() async throws -> MailProviderAuthorization
    func fetchMessages() async throws -> [MailMessage]
    func send(_ message: MailOutgoingMessage) async throws
}
