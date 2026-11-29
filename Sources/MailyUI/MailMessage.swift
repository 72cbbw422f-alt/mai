import Foundation

public enum MailAccount: String, CaseIterable, Identifiable {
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

public struct MailMessage: Identifiable, Equatable {
    public let id: UUID
    public var sender: String
    public var subject: String
    public var preview: String
    public var timeLabel: String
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
        sender: String,
        subject: String,
        preview: String,
        timeLabel: String,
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
        self.sender = sender
        self.subject = subject
        self.preview = preview
        self.timeLabel = timeLabel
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

public enum MailSwipeAction {
    case archive
    case delete
    case toggleRead
    case snooze
}
