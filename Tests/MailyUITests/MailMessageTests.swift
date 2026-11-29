import XCTest
@testable import MailyUI

final class MailMessageTests: XCTestCase {
    private func makeMessage() -> MailMessage {
        MailMessage(
            sender: "IKEA Family",
            subject: "A little inspiration for home",
            preview: "Discover this month's ideas and new arrivals",
            timeLabel: "08:16",
            account: .gmail,
            initials: "I",
            category: "Newsletter"
        )
    }

    func testAllMailIncludesBothAccounts() {
        XCTAssertTrue(InboxScope.all.includes(.iCloud))
        XCTAssertTrue(InboxScope.all.includes(.gmail))
    }

    func testAccountScopesOnlyIncludeTheirOwnAccount() {
        XCTAssertTrue(InboxScope.iCloud.includes(.iCloud))
        XCTAssertFalse(InboxScope.iCloud.includes(.gmail))
        XCTAssertTrue(InboxScope.gmail.includes(.gmail))
        XCTAssertFalse(InboxScope.gmail.includes(.iCloud))
    }

    func testMessageKeepsIndependentStatusFlags() {
        let message = MailMessage(
            sender: "Example",
            subject: "A subject",
            preview: "A preview",
            timeLabel: "09:00",
            account: .iCloud,
            initials: "E",
            isUnread: true,
            isImportant: true,
            isFlagged: true,
            isVIP: true,
            needsReply: true,
            isWaitingForReply: true,
            isToDo: true,
            category: "Personal"
        )

        XCTAssertTrue(message.isUnread)
        XCTAssertTrue(message.isImportant)
        XCTAssertTrue(message.isFlagged)
        XCTAssertTrue(message.isVIP)
        XCTAssertTrue(message.needsReply)
        XCTAssertTrue(message.isWaitingForReply)
        XCTAssertTrue(message.isToDo)
        XCTAssertEqual(message.account, .iCloud)
    }

    func testSearchMatchesSenderSubjectPreviewAndCategory() {
        let message = makeMessage()

        XCTAssertTrue(message.matches(searchQuery: "ikea"))
        XCTAssertTrue(message.matches(searchQuery: "inspiration"))
        XCTAssertTrue(message.matches(searchQuery: "new arrivals"))
        XCTAssertTrue(message.matches(searchQuery: "newsletter"))
    }

    func testSearchTrimsWhitespaceAndTreatsEmptyQueryAsMatch() {
        let message = makeMessage()

        XCTAssertTrue(message.matches(searchQuery: "  IKEA  "))
        XCTAssertTrue(message.matches(searchQuery: "   "))
    }

    func testDefaultSwipeConfigurationMatchesProductDirection() {
        let config = MailSwipeConfiguration.standard
        XCTAssertEqual(config.action(for: -60), .archive)
        XCTAssertEqual(config.action(for: -170), .delete)
        XCTAssertEqual(config.action(for: 60), .toggleRead)
        XCTAssertEqual(config.action(for: 170), .snooze)
        XCTAssertNil(config.action(for: 20))
    }

    func testSwipeConfigurationCanBeCustomizedAndEncoded() throws {
        let config = MailSwipeConfiguration(
            leftShort: .star,
            leftLong: .delete,
            rightShort: .markImportant,
            rightLong: .archive
        )

        XCTAssertEqual(config.action(for: -60), .star)
        XCTAssertEqual(config.action(for: -170), .delete)
        XCTAssertEqual(config.action(for: 60), .markImportant)
        XCTAssertEqual(config.action(for: 170), .archive)

        let data = try JSONEncoder().encode(config)
        XCTAssertEqual(try JSONDecoder().decode(MailSwipeConfiguration.self, from: data), config)
    }

    func testConversationGroupsOnlyMatchingProviderThreadWithinSameAccount() {
        let threadA1 = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Plan", preview: "First", timeLabel: "10:00", account: .gmail, initials: "A", category: "Personal")
        let threadA2 = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Re: Plan", preview: "Second", timeLabel: "10:05", account: .gmail, initials: "A", category: "Personal", isUnread: false)
        let sameIDOtherAccount = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Plan", preview: "Other mailbox", timeLabel: "10:06", account: .iCloud, initials: "A", category: "Personal")
        let unrelated = MailMessage(sender: "Alex", subject: "Plan", preview: "No thread metadata", timeLabel: "10:07", account: .gmail, initials: "A", category: "Personal")

        let conversations = MailConversation.group([threadA1, threadA2, sameIDOtherAccount, unrelated])

        XCTAssertEqual(conversations.count, 2)
        XCTAssertEqual(conversations[0].account, .gmail)
        XCTAssertEqual(conversations[0].messageCount, 2)
        XCTAssertEqual(conversations[0].unreadCount, 1)
        XCTAssertEqual(conversations[0].latestMessage.id, threadA1.id)
        XCTAssertEqual(conversations[1].account, .iCloud)
        XCTAssertEqual(conversations[1].messageCount, 1)
    }

    func testConversationRejectsMixedThreadsAndEmptyThreadIDs() {
        let first = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Plan", preview: "One", timeLabel: "10:00", account: .gmail, initials: "A", category: "Personal")
        let second = MailMessage(threadID: "thread-2", sender: "Alex", subject: "Other", preview: "Two", timeLabel: "10:05", account: .gmail, initials: "A", category: "Personal")
        let noThread = MailMessage(threadID: "", sender: "Alex", subject: "Empty", preview: "Three", timeLabel: "10:10", account: .gmail, initials: "A", category: "Personal")

        XCTAssertNil(MailConversation(messages: [first, second]))
        XCTAssertTrue(MailConversation.group([noThread]).isEmpty)
    }

    func testOpeningConversationMarksEveryMessageReadOnlyInThatAccountAndThread() {
        let first = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Plan", preview: "First", timeLabel: "10:00", account: .gmail, initials: "A", isUnread: true, category: "Personal")
        let second = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Re: Plan", preview: "Second", timeLabel: "10:05", account: .gmail, initials: "A", isUnread: true, category: "Personal")
        let otherThread = MailMessage(threadID: "thread-2", sender: "Alex", subject: "Other", preview: "Other thread", timeLabel: "10:06", account: .gmail, initials: "A", isUnread: true, category: "Personal")
        let otherAccount = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Other mailbox", preview: "iCloud", timeLabel: "10:07", account: .iCloud, initials: "A", isUnread: true, category: "Personal")

        let updated = MailConversation.markingAllAsRead(
            in: [first, second, otherThread, otherAccount],
            account: .gmail,
            threadID: "thread-1"
        )

        XCTAssertFalse(updated[0].isUnread)
        XCTAssertFalse(updated[1].isUnread)
        XCTAssertTrue(updated[2].isUnread)
        XCTAssertTrue(updated[3].isUnread)
    }

    func testReplyDraftUsesConversationAccountAndReplySubject() {
        let first = MailMessage(threadID: "thread-7", sender: "Morgan", subject: "Project update", preview: "Earlier note", timeLabel: "09:00", account: .gmail, initials: "M", category: "Personal")
        let latest = MailMessage(threadID: "thread-7", sender: "Morgan", subject: "Re: Project update", preview: "Latest note", timeLabel: "09:30", account: .gmail, initials: "M", category: "Personal")
        let conversation = MailConversation(messages: [latest, first])!

        let reply = MailReplyDraft(conversation: conversation, mode: .reply)
        let replyAll = MailReplyDraft(conversation: conversation, mode: .replyAll)

        XCTAssertEqual(reply.account, .gmail)
        XCTAssertEqual(reply.threadID, "thread-7")
        XCTAssertEqual(reply.recipient, "Morgan")
        XCTAssertEqual(reply.subject, "Re: Project update")
        XCTAssertEqual(reply.mode, .reply)
        XCTAssertEqual(replyAll.mode, .replyAll)
    }

    func testReplyDraftAddsReplyPrefixWhenMissing() {
        let message = MailMessage(threadID: "thread-8", sender: "Sam", subject: "Meeting notes", preview: "Notes", timeLabel: "11:00", account: .iCloud, initials: "S", category: "Personal")
        let conversation = MailConversation(messages: [message])!

        XCTAssertEqual(MailReplyDraft(conversation: conversation, mode: .reply).subject, "Re: Meeting notes")
    }

    func testSearchDoesNotMatchUnrelatedText() {
        XCTAssertFalse(makeMessage().matches(searchQuery: "airport"))
    }
}
