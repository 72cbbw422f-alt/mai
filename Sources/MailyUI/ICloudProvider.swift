import Foundation

public struct ICloudInboxDelta {
    public let changedMessages: [MailMessage]
    public let removedMessageIDs: Set<String>
    public let messageFlags: [ICloudMessageFlags]

    public init(changedMessages: [MailMessage], removedMessageIDs: Set<String>, messageFlags: [ICloudMessageFlags] = []) {
        self.changedMessages = changedMessages
        self.removedMessageIDs = removedMessageIDs
        self.messageFlags = messageFlags
    }
}

/// iCloud Mail adapter. Credentials are read from Keychain and never copied
/// into the provider-neutral message model. SMTP is opt-in until a production
/// STARTTLS-capable transport is supplied.
public struct ICloudProvider: MailProvider {
    public let account: MailAccount = .iCloud

    public var capabilities: MailProviderCapabilities {
        MailProviderCapabilities(
            supportsAuthorization: false,
            supportsFetching: true,
            supportsSending: makeSMTPTransport != nil
        )
    }

    private let configuration: ICloudMailConfiguration
    private let credentialStore: any MailCredentialStoring
    private let makeTransport: @Sendable () -> any ICloudIMAPLineTransport
    private let makeSMTPTransport: (@Sendable () -> any ICloudSMTPLineTransport)?

    public init(
        configuration: ICloudMailConfiguration,
        credentialStore: any MailCredentialStoring = KeychainMailCredentialStore(),
        makeTransport: @escaping @Sendable () -> any ICloudIMAPLineTransport = { ICloudNWIMAPTransport() },
        makeSMTPTransport: (@Sendable () -> any ICloudSMTPLineTransport)? = nil
    ) {
        self.configuration = configuration
        self.credentialStore = credentialStore
        self.makeTransport = makeTransport
        self.makeSMTPTransport = makeSMTPTransport
    }

    public func authorize() async throws -> MailProviderAuthorization {
        throw MailProviderError.unsupportedOperation
    }

    public func fetchMessages() async throws -> [MailMessage] {
        try await fetchChanges(existingProviderIDs: []).changedMessages
    }

    /// Compares the server UID set with the locally known UIDs. Only unknown
    /// messages are downloaded; UIDs no longer in INBOX are reported as removals.
    public func fetchChanges(existingProviderIDs: Set<String>) async throws -> ICloudInboxDelta {
        guard let password = try credentialStore.read(for: .iCloud, kind: .appPassword),
              !password.isEmpty else {
            throw MailProviderError.authorizationRequired
        }

        let client = ICloudIMAPClient(transport: makeTransport())
        try await client.authenticate(configuration: configuration, appPassword: password)
        defer { Task { await client.disconnect() } }

        let uids = try await client.fetchInboxUIDs()
        let serverUIDs = Set(uids)
        let removedIDs = existingProviderIDs.subtracting(serverUIDs)
        let recentUIDs = Array(uids.filter { !existingProviderIDs.contains($0) }.suffix(100).reversed())
        // Only refresh flags for messages already represented locally and the
        // newest messages downloaded below, rather than every UID in the mailbox.
        let flagUIDs = Array(existingProviderIDs.intersection(serverUIDs)).union(recentUIDs).sorted()
        let messageFlags = try await client.fetchInboxFlags(uids: flagUIDs)
        var messages: [MailMessage] = []
        messages.reserveCapacity(recentUIDs.count)

        for uid in recentUIDs {
            let parsed = try await client.fetchParsedMessage(uid: uid)
            let mime = try ICloudMIMEBody(data: parsed.body)
            let plainText = mime.plainText ?? Self.textFallback(from: mime.html)
            let sender = parsed.headers.from
            let senderName = sender?.name.isEmpty == false ? sender!.name : (sender?.email ?? "Unknown sender")
            let sentAt = parsed.headers.date
            let body = plainText ?? ""
            let preview = body
                .split(whereSeparator: { $0.isNewline })
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let initials = senderName.split(whereSeparator: { $0.isWhitespace }).prefix(2)
                .compactMap { $0.first }.map(String.init).joined().uppercased()

            messages.append(MailMessage(
                providerMessageID: uid,
                rfcMessageID: parsed.headers.messageID,
                threadID: nil,
                sender: senderName,
                senderEmail: sender?.email,
                toRecipients: parsed.headers.to,
                ccRecipients: parsed.headers.cc,
                subject: parsed.headers.subject.isEmpty ? "(No subject)" : parsed.headers.subject,
                preview: String(preview.prefix(160)),
                bodyText: body,
                timeLabel: sentAt?.formatted(date: .omitted, time: .shortened) ?? "",
                sentAt: sentAt,
                account: .iCloud,
                initials: initials.isEmpty ? "?" : initials,
                isUnread: true,
                category: "Inbox"
            ))
        }

        return ICloudInboxDelta(changedMessages: messages, removedMessageIDs: removedIDs, messageFlags: messageFlags)
    }

    /// Applies supported read/star changes to the iCloud mailbox on the server.
    public func perform(_ action: MailSwipeAction, on message: MailMessage) async throws {
        guard message.account == .iCloud, let uid = message.providerMessageID, !uid.isEmpty else { throw MailProviderError.invalidMessage }
        let flagUpdate: (ICloudStoreFlag, Bool)?
        let moveDestination: ICloudMailboxDestination?
        switch action {
        case .toggleRead:
            flagUpdate = (.seen, message.isUnread)
            moveDestination = nil
        case .star:
            flagUpdate = (.flagged, !message.isFlagged)
            moveDestination = nil
        case .archive:
            flagUpdate = nil
            moveDestination = .archive
        case .delete:
            flagUpdate = nil
            moveDestination = .trash
        default:
            throw MailProviderError.unsupportedOperation
        }
        guard let password = try credentialStore.read(for: .iCloud, kind: .appPassword), !password.isEmpty else { throw MailProviderError.authorizationRequired }
        let client = ICloudIMAPClient(transport: makeTransport())
        try await client.authenticate(configuration: configuration, appPassword: password)
        do {
            if let (flag, enabled) = flagUpdate {
                try await client.setFlag(uid: uid, flag: flag, enabled: enabled)
            } else if let destination = moveDestination {
                try await client.move(uid: uid, to: destination)
            }
            await client.disconnect()
        } catch {
            await client.disconnect()
            throw error
        }
    }

    public func send(_ message: MailOutgoingMessage) async throws {
        guard message.account == .iCloud, message.hasRecipients else {
            throw MailProviderError.invalidMessage
        }
        guard let makeSMTPTransport else {
            throw MailProviderError.unsupportedOperation
        }
        guard let password = try credentialStore.read(for: .iCloud, kind: .appPassword),
              !password.isEmpty else {
            throw MailProviderError.authorizationRequired
        }

        let client = ICloudSMTPClient(transport: makeSMTPTransport())
        try await client.send(
            configuration: configuration,
            appPassword: password,
            message: message
        )
    }

    private static func textFallback(from html: String?) -> String? {
        guard let html else { return nil }
        let withoutTags = html.replacingOccurrences(
            of: "<[^>]+>",
            with: " ",
            options: .regularExpression
        )
        return withoutTags
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
