import Foundation

public struct GmailHistoryDelta: Equatable {
    public let changedMessages: [MailMessage]
    public let removedMessageIDs: Set<String>
    public let historyID: String
}

/// Read-capable Gmail provider backed by Gmail REST API and secure token renewal.
/// Sending remains disabled until MIME composition and delivery are implemented.
public struct GmailProvider: MailProvider {
    public let account: MailAccount = .gmail
    public let capabilities = MailProviderCapabilities(
        supportsAuthorization: true,
        supportsFetching: true,
        supportsSending: true,
        supportsServerSideSearch: false,
        supportsUnsubscribe: false
    )

    private let client: GmailAPIClient
    private let credentialManager: GmailCredentialManager
    private let configuration: GmailOAuthConfiguration
    private let pageSize: Int

    public init(
        configuration: GmailOAuthConfiguration,
        credentialManager: GmailCredentialManager = GmailCredentialManager(),
        session: URLSession = .shared,
        pageSize: Int = 50
    ) {
        self.configuration = configuration
        self.pageSize = min(max(pageSize, 1), 100)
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

    /// Fetches a bounded number of newest inbox pages and resolves each message.
    /// The page bound avoids unexpectedly large network bursts on first connection.
    public func fetchMessages() async throws -> [MailMessage] {
        try await fetchMessages(maxPages: 3)
    }

    public func fetchMessages(maxPages: Int) async throws -> [MailMessage] {
        let pageLimit = min(max(maxPages, 1), 20)
        var pageToken: String?
        var references: [GmailMessagePage.MessageReference] = []

        for _ in 0..<pageLimit {
            let page = try await client.listMessages(maxResults: pageSize, pageToken: pageToken)
            references.append(contentsOf: page.messages ?? [])
            guard let next = page.nextPageToken, !next.isEmpty else { break }
            pageToken = next
        }

        // Resolve messages in small concurrent batches. This is faster than a
        // serial loop without opening an unbounded number of requests at once.
        let client = self.client
        let concurrencyLimit = 8
        var ordered = Array<MailMessage?>(repeating: nil, count: references.count)

        for batchStart in stride(from: 0, to: references.count, by: concurrencyLimit) {
            let batchEnd = min(batchStart + concurrencyLimit, references.count)
            try await withThrowingTaskGroup(of: (Int, MailMessage).self) { group in
                for index in batchStart..<batchEnd {
                    let reference = references[index]
                    group.addTask {
                        let fullMessage = try await client.message(id: reference.id)
                        return (index, GmailMessageMapper.map(fullMessage))
                    }
                }
                for try await (index, message) in group {
                    ordered[index] = message
                }
            }
        }
        return ordered.compactMap { $0 }
    }

    /// Fetches changes since a previously persisted Gmail history watermark.
    /// A 404 is intentionally surfaced so the caller can perform a full resync
    /// when Google has expired the requested history window.
    public func fetchHistoryChanges(since historyID: String) async throws -> GmailHistoryDelta {
        guard !historyID.isEmpty else { throw MailProviderError.invalidAccount }
        var pageToken: String?
        var changedIDs = Set<String>()
        var deletedIDs = Set<String>()
        var latestHistoryID = historyID

        repeat {
            let page = try await client.history(startHistoryID: historyID, pageToken: pageToken)
            if let value = page.historyId { latestHistoryID = value }
            for record in page.history ?? [] {
                for message in record.messages ?? [] { changedIDs.insert(message.id) }
                for item in record.messagesAdded ?? [] { changedIDs.insert(item.message.id) }
                for item in record.labelsAdded ?? [] { changedIDs.insert(item.message.id) }
                for item in record.labelsRemoved ?? [] { changedIDs.insert(item.message.id) }
                for item in record.messagesDeleted ?? [] {
                    deletedIDs.insert(item.message.id)
                    changedIDs.remove(item.message.id)
                }
            }
            pageToken = page.nextPageToken
        } while pageToken?.isEmpty == false

        // Resolve deletions after collecting every record: the aggregate
        // messages array can also reference an ID marked deleted elsewhere.
        changedIDs.subtract(deletedIDs)
        let ids = Array(changedIDs).sorted()
        var fetchedByID = [String: MailMessage]()
        for batchStart in stride(from: 0, to: ids.count, by: 8) {
            let batchEnd = min(batchStart + 8, ids.count)
            try await withThrowingTaskGroup(of: (String, MailMessage?).self) { group in
                for id in ids[batchStart..<batchEnd] {
                    group.addTask {
                        do {
                            let message = try await client.message(id: id)
                            guard (message.labelIds ?? []).contains("INBOX") else { return (id, nil) }
                            return (id, GmailMessageMapper.map(message))
                        } catch GmailAPIError.httpStatus(404) {
                            return (id, nil)
                        }
                    }
                }
                for try await (id, message) in group {
                    if let message { fetchedByID[id] = message } else { deletedIDs.insert(id) }
                }
            }
        }
        // Task-group completion order is nondeterministic; return changes in
        // stable provider-ID order so inbox refreshes do not reshuffle rows.
        let fetched = ids.compactMap { fetchedByID[$0] }
        return GmailHistoryDelta(changedMessages: fetched, removedMessageIDs: deletedIDs, historyID: latestHistoryID)
    }

    /// Applies a user action to the remote Gmail message. Delete uses Trash so it remains recoverable.
    public func perform(_ action: MailSwipeAction, on message: MailMessage) async throws {
        guard message.account == .gmail, let id = message.providerMessageID, !id.isEmpty else {
            throw MailProviderError.invalidMessage
        }
        switch action {
        case .archive:
            try await client.modifyMessage(id: id, removeLabelIDs: ["INBOX"])
        case .delete:
            try await client.trashMessage(id: id)
        case .toggleRead:
            if message.isUnread { try await client.modifyMessage(id: id, removeLabelIDs: ["UNREAD"]) }
            else { try await client.modifyMessage(id: id, addLabelIDs: ["UNREAD"]) }
        case .star:
            if message.isFlagged { try await client.modifyMessage(id: id, removeLabelIDs: ["STARRED"]) }
            else { try await client.modifyMessage(id: id, addLabelIDs: ["STARRED"]) }
        case .markImportant:
            if message.isImportant { try await client.modifyMessage(id: id, removeLabelIDs: ["IMPORTANT"]) }
            else { try await client.modifyMessage(id: id, addLabelIDs: ["IMPORTANT"]) }
        case .snooze:
            throw MailProviderError.unsupportedOperation
        }
    }

    public func send(_ message: MailOutgoingMessage) async throws {
        guard message.account == .gmail, message.hasRecipients else {
            throw MailProviderError.invalidMessage
        }
        let raw = try GmailMIMEBuilder.rawMessage(from: message)
        try await client.sendMessage(raw: raw)
    }
}
