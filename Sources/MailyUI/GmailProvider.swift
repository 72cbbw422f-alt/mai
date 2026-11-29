import Foundation

public struct GmailHistoryDelta: Equatable {\n    public let changedMessages: [MailMessage]\n    public let removedMessageIDs: Set<String>\n    public let historyID: String\n}\n\n/// Read-capable Gmail provider backed by Gmail REST API and secure token renewal.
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

    /// Fetches changes since a previously persisted Gmail history watermark.\n    /// A 404 is intentionally surfaced so the caller can perform a full resync\n    /// when Google has expired the requested history window.\n    public func fetchHistoryChanges(since historyID: String) async throws -> GmailHistoryDelta {\n        guard !historyID.isEmpty else { throw MailProviderError.invalidAccount }\n        var pageToken: String?\n        var changedIDs = Set<String>()\n        var deletedIDs = Set<String>()\n        var latestHistoryID = historyID\n\n        repeat {\n            let page = try await client.history(startHistoryID: historyID, pageToken: pageToken)\n            if let value = page.historyId { latestHistoryID = value }\n            for record in page.history ?? [] {\n                for message in record.messages ?? [] { changedIDs.insert(message.id) }\n                for item in record.messagesAdded ?? [] { changedIDs.insert(item.message.id) }\n                for item in record.labelsAdded ?? [] { changedIDs.insert(item.message.id) }\n                for item in record.labelsRemoved ?? [] { changedIDs.insert(item.message.id) }\n                for item in record.messagesDeleted ?? [] {\n                    deletedIDs.insert(item.message.id)\n                    changedIDs.remove(item.message.id)\n                }\n            }\n            pageToken = page.nextPageToken\n        } while pageToken?.isEmpty == false\n\n        let ids = Array(changedIDs).sorted()\n        var fetched = [MailMessage]()\n        for batchStart in stride(from: 0, to: ids.count, by: 8) {\n            let batchEnd = min(batchStart + 8, ids.count)\n            try await withThrowingTaskGroup(of: (String, MailMessage?).self) { group in\n                for id in ids[batchStart..<batchEnd] {\n                    group.addTask {\n                        do {\n                            let message = try await client.message(id: id)\n                            guard (message.labelIds ?? []).contains("INBOX") else { return (id, nil) }\n                            return (id, GmailMessageMapper.map(message))\n                        } catch GmailAPIError.httpStatus(404) {\n                            return (id, nil)\n                        }\n                    }\n                }\n                for try await (id, message) in group {\n                    if let message { fetched.append(message) } else { deletedIDs.insert(id) }\n                }\n            }\n        }\n        return GmailHistoryDelta(changedMessages: fetched, removedMessageIDs: deletedIDs, historyID: latestHistoryID)\n    }\n\n    public func send(_ message: MailOutgoingMessage) async throws {
        throw MailProviderError.unsupportedOperation
    }
}
