import Foundation

public enum MailAccount: String, CaseIterable, Identifiable, Codable {
    case iCloud
    case gmail

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .iCloud: "iCloud"
        case .gmail: "Gmail"
        }
    }
}

public enum InboxScope: String, CaseIterable, Identifiable {
    case all
    case iCloud
    case gmail

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All mail"
        case .iCloud: "iCloud"
        case .gmail: "Gmail"
        }
    }

    public func includes(_ account: MailAccount) -> Bool {
        switch self {
        case .all: true
        case .iCloud: account == .iCloud
        case .gmail: account == .gmail
        }
    }
}

public struct MailAddress: Equatable, Identifiable, Codable {
    public var name: String
    public var email: String?

    public var id: String { email?.lowercased() ?? name.lowercased() }

    public var displaySummary: String {
        guard let email, !email.isEmpty else { return name }
        return name.isEmpty ? email : "\(name) <\(email)>"
    }

    public init(name: String, email: String? = nil) {
        self.name = name
        self.email = email
    }

    /// Lightweight syntax validation for addresses entered into the local reply composer.
    /// Provider validation remains authoritative once mailbox integration exists.
    public static func isValidEmailAddress(_ value: String) -> Bool {
        let email = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !email.contains(where: \.isWhitespace) else { return false }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = parts[0]
        let domain = parts[1]
        guard !local.isEmpty, !domain.isEmpty,
              !local.hasPrefix("."), !local.hasSuffix("."),
              !local.contains(".."),
              domain.contains("."),
              !domain.hasPrefix("."), !domain.hasSuffix("."),
              !domain.contains("..") else { return false }
        return true
    }
}

public struct MailMessage: Identifiable, Equatable, Codable {
    public let id: UUID
    /// Stable provider message identifier, retained across inbox refreshes.
    public var providerMessageID: String?
    /// RFC 5322 Message-ID header used to construct standards-compliant replies.
    public var rfcMessageID: String?
    /// Provider-supplied conversation/thread identifier. Nil means this message stands alone.
    public var threadID: String?
    public var sender: String
    /// Verified sender address supplied by the mailbox provider, when available.
    public var senderEmail: String?
    /// Provider-supplied visible recipients for reply-all composition.
    public var toRecipients: [MailAddress]
    public var ccRecipients: [MailAddress]
    public var subject: String
    public var preview: String
    /// Decoded plain-text body supplied by the mailbox provider, when available.
    public var bodyText: String?
    public var timeLabel: String
    /// Absolute provider timestamp; nil for preview data or providers without a parsed date.
    public var sentAt: Date?
    public var account: MailAccount
    public var initials: String
    public var isUnread: Bool
    public var isImportant: Bool
    public var isFlagged: Bool
    public var isVIP: Bool
    public var needsReply: Bool
    public var isWaitingForReply: Bool
    public var isToDo: Bool
    public var category: String

    /// Matches a search query against the sender, subject, preview and category.
    public func matches(searchQuery: String) -> Bool {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return sender.localizedStandardContains(query)
            || subject.localizedStandardContains(query)
            || preview.localizedStandardContains(query)
            || category.localizedStandardContains(query)
    }

    public init(
        id: UUID = UUID(),
        providerMessageID: String? = nil,
        rfcMessageID: String? = nil,
        threadID: String? = nil,
        sender: String,
        senderEmail: String? = nil,
        toRecipients: [MailAddress] = [],
        ccRecipients: [MailAddress] = [],
        subject: String,
        preview: String,
        bodyText: String? = nil,
        timeLabel: String,
        sentAt: Date? = nil,
        account: MailAccount,
        initials: String,
        isUnread: Bool = true,
        isImportant: Bool = false,
        isFlagged: Bool = false,
        isVIP: Bool = false,
        needsReply: Bool = false,
        isWaitingForReply: Bool = false,
        isToDo: Bool = false,
        category: String
    ) {
        self.id = id
        self.providerMessageID = providerMessageID
        self.rfcMessageID = rfcMessageID
        self.threadID = threadID
        self.sender = sender
        self.senderEmail = senderEmail
        self.toRecipients = toRecipients
        self.ccRecipients = ccRecipients
        self.subject = subject
        self.preview = preview
        self.bodyText = bodyText
        self.timeLabel = timeLabel
        self.sentAt = sentAt
        self.account = account
        self.initials = initials
        self.isUnread = isUnread
        self.isImportant = isImportant
        self.isFlagged = isFlagged
        self.isVIP = isVIP
        self.needsReply = needsReply
        self.isWaitingForReply = isWaitingForReply
        self.isToDo = isToDo
        self.category = category
    }
}

/// A message temporarily removed from the inbox until its local wake-up date.
public struct SnoozedMail: Identifiable, Equatable, Codable {
    public var message: MailMessage
    public var wakeAt: Date

    public var id: UUID { message.id }

    public init(message: MailMessage, wakeAt: Date) {
        self.message = message
        self.wakeAt = wakeAt
    }
}



public extension MailMessage {
    /// Applies an incremental provider delta without disturbing local-only preview
    /// rows or user workflow flags on messages that remain in the inbox.
    static func applyingHistoryDelta(
        existing: [MailMessage],
        changed: [MailMessage],
        removedProviderIDs: Set<String>,
        account: MailAccount
    ) -> [MailMessage] {
        let otherAccounts = existing.filter { $0.account != account }
        let localOnly = existing.filter { $0.account == account && $0.providerMessageID == nil }
        let retainedProviderMessages = existing.filter { message in
            guard message.account == account,
                  let providerID = message.providerMessageID else { return false }
            return !removedProviderIDs.contains(providerID)
        }
        let refreshed = reconcilingProviderRefresh(
            existing: retainedProviderMessages,
            fetched: changed,
            account: account
        )
        return otherAccounts + localOnly + refreshed
    }

    /// Applies iCloud server-owned read and flag state while preserving local workflow metadata.
    static func applyingICloudFlags(existing: [MailMessage], flags: [ICloudMessageFlags]) -> [MailMessage] {
        let byUID = Dictionary(flags.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        return existing.map { message in
            guard message.account == .iCloud, let uid = message.providerMessageID, let server = byUID[uid] else { return message }
            var updated = message
            updated.isUnread = server.isUnread
            updated.isFlagged = server.isFlagged
            return updated
        }
    }
    /// Reconciles a refreshed provider snapshot with the current inbox.
    /// Provider IDs preserve local row identity and user-defined workflow flags,
    /// while provider-owned fields (read/star/important/body/recipients) stay fresh.
    static func reconcilingProviderRefresh(
        existing: [MailMessage],
        fetched: [MailMessage],
        account: MailAccount
    ) -> [MailMessage] {
        let existingByProviderID = Dictionary(
            existing.compactMap { message -> (String, MailMessage)? in
                guard message.account == account,
                      let providerID = message.providerMessageID,
                      !providerID.isEmpty else { return nil }
                return (providerID, message)
            },
            uniquingKeysWith: { first, _ in first }
        )

        return fetched.map { incoming in
            guard incoming.account == account,
                  let providerID = incoming.providerMessageID,
                  let previous = existingByProviderID[providerID] else { return incoming }
            var refreshed = incoming
            refreshed = MailMessage(
                id: previous.id,
                providerMessageID: incoming.providerMessageID,
                rfcMessageID: incoming.rfcMessageID,
                threadID: incoming.threadID,
                sender: incoming.sender,
                senderEmail: incoming.senderEmail,
                toRecipients: incoming.toRecipients,
                ccRecipients: incoming.ccRecipients,
                subject: incoming.subject,
                preview: incoming.preview,
                bodyText: incoming.bodyText,
                timeLabel: incoming.timeLabel,
                sentAt: incoming.sentAt,
                account: incoming.account,
                initials: incoming.initials,
                isUnread: incoming.isUnread,
                isImportant: incoming.isImportant,
                isFlagged: incoming.isFlagged,
                isVIP: previous.isVIP,
                needsReply: previous.needsReply,
                isWaitingForReply: previous.isWaitingForReply,
                isToDo: previous.isToDo,
                category: incoming.category
            )
            return refreshed
        }
    }
}


/// A provider-backed conversation. Messages are grouped only by an explicit thread ID,
/// and only within the same account, so unrelated messages are never merged by subject.
public struct MailConversation: Identifiable, Equatable {
    public let account: MailAccount
    public let threadID: String
    public let messages: [MailMessage]

    public var id: String { "\(account.rawValue):\(threadID)" }
    public var messageCount: Int { messages.count }
    public var unreadCount: Int { messages.filter(\.isUnread).count }
    public var latestMessage: MailMessage { messages[0] }

    public init?(messages: [MailMessage]) {
        guard let first = messages.first,
              let threadID = first.threadID,
              !threadID.isEmpty,
              messages.allSatisfy({ $0.account == first.account && $0.threadID == threadID }) else {
            return nil
        }
        self.account = first.account
        self.threadID = threadID
        // Sort known provider timestamps newest-first. Undated preview/imported messages
        // retain their original relative order and follow dated messages.
        self.messages = messages.enumerated().sorted { lhs, rhs in
            switch (lhs.element.sentAt, rhs.element.sentAt) {
            case let (left?, right?):
                if left == right { return lhs.offset < rhs.offset }
                return left > right
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return lhs.offset < rhs.offset
            }
        }.map(\.element)
    }

    /// Returns a copy of the message collection with every message in one provider
    /// conversation marked as read. Other accounts and threads are left unchanged.
    public static func markingAllAsRead(
        in messages: [MailMessage],
        account: MailAccount,
        threadID: String
    ) -> [MailMessage] {
        messages.map { message in
            guard message.account == account, message.threadID == threadID else { return message }
            var updated = message
            updated.isUnread = false
            return updated
        }
    }

    /// Preserves the order in which conversations first appear in the supplied inbox.
    /// Messages without provider thread metadata remain individual conversations.
    public static func group(_ messages: [MailMessage]) -> [MailConversation] {
        var grouped: [String: [MailMessage]] = [:]
        var order: [String] = []

        for message in messages {
            guard let threadID = message.threadID, !threadID.isEmpty else { continue }
            let key = "\(message.account.rawValue):\(threadID)"
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(message)
        }

        return order.compactMap { key in
            grouped[key].flatMap(MailConversation.init(messages:))
        }
    }
}


public enum MailReplyMode: String, CaseIterable, Identifiable {
    case reply
    case replyAll

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .reply: "Reply"
        case .replyAll: "Reply all"
        }
    }
}

/// Optional identity supplied by a connected mailbox or explicit account settings.
public struct MailAccountIdentity: Equatable {
    public let account: MailAccount
    public let emailAddress: String

    public init(account: MailAccount, emailAddress: String) {
        self.account = account
        self.emailAddress = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A local reply draft. Provider delivery is deliberately handled by a future account integration.
public struct MailReplyDraft: Equatable {
    public let account: MailAccount
    public let threadID: String
    public let inReplyToMessageID: String?
    public let mode: MailReplyMode
    public let recipients: [MailAddress]
    public var recipient: String { recipients.first?.name ?? "" }
    public var recipientEmail: String? { recipients.first?.email }
    public var recipientSummary: String {
        recipients.map(\.displaySummary).joined(separator: ", ")
    }
    public let subject: String
    public var body: String

    public init(conversation: MailConversation, mode: MailReplyMode, identity: MailAccountIdentity? = nil, body: String = "") {
        let latest = conversation.latestMessage
        self.account = conversation.account
        self.threadID = conversation.threadID
        self.inReplyToMessageID = latest.rfcMessageID
        self.mode = mode

        let sender = MailAddress(name: latest.sender, email: latest.senderEmail)
        let candidates = mode == .reply
            ? [sender]
            : [sender] + latest.toRecipients + latest.ccRecipients
        let ownEmail = identity?.account == conversation.account ? identity?.emailAddress.lowercased() : nil
        var seen = Set<String>()
        self.recipients = candidates.filter { address in
            let normalizedEmail = address.email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if mode == .replyAll, let ownEmail, !ownEmail.isEmpty, normalizedEmail == ownEmail {
                return false
            }
            let key = normalizedEmail ?? address.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { return false }
            return seen.insert(key).inserted
        }
        self.subject = latest.subject.lowercased().hasPrefix("re:")
            ? latest.subject
            : "Re: " + latest.subject
        self.body = body
    }
}

public enum MailSwipeAction: String, CaseIterable, Identifiable, Codable {
    case archive
    case delete
    case toggleRead
    case snooze
    case star
    case markImportant

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .archive: "Archive"
        case .delete: "Delete"
        case .toggleRead: "Read / Unread"
        case .snooze: "Snooze"
        case .star: "Flag"
        case .markImportant: "Important"
        }
    }

    public var symbol: String {
        switch self {
        case .archive: "archivebox"
        case .delete: "trash"
        case .toggleRead: "envelope.open"
        case .snooze: "clock"
        case .star: "flag"
        case .markImportant: "exclamationmark"
        }
    }
}

/// Four independently configurable actions, shared by a mailbox provider or account.
public struct MailSwipeConfiguration: Equatable, Codable {
    public var leftShort: MailSwipeAction
    public var leftLong: MailSwipeAction
    public var rightShort: MailSwipeAction
    public var rightLong: MailSwipeAction

    public init(
        leftShort: MailSwipeAction = .archive,
        leftLong: MailSwipeAction = .delete,
        rightShort: MailSwipeAction = .toggleRead,
        rightLong: MailSwipeAction = .snooze
    ) {
        self.leftShort = leftShort
        self.leftLong = leftLong
        self.rightShort = rightShort
        self.rightLong = rightLong
    }

    public static let standard = MailSwipeConfiguration()

    public func action(for translation: CGFloat) -> MailSwipeAction? {
        if translation <= -150 { return leftLong }
        if translation <= -52 { return leftShort }
        if translation >= 150 { return rightLong }
        if translation >= 52 { return rightShort }
        return nil
    }
}
