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
        let threadA2 = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Re: Plan", preview: "Second", timeLabel: "10:05", account: .gmail, initials: "A", isUnread: false, category: "Personal")
        let sameIDOtherAccount = MailMessage(threadID: "thread-1", sender: "Alex", subject: "Plan", preview: "Other mailbox", timeLabel: "10:06", account: .iCloud, initials: "A", category: "Personal")
        let unrelated = MailMessage(sender: "Alex", subject: "Plan", preview: "No thread metadata", timeLabel: "10:07", account: .gmail, initials: "A", category: "Personal")

        let conversations = MailConversation.group([threadA1, threadA2, sameIDOtherAccount, unrelated])

        XCTAssertEqual(conversations.count, 2)
        XCTAssertEqual(conversations[0].account, MailAccount.gmail)
        XCTAssertEqual(conversations[0].messageCount, 2)
        XCTAssertEqual(conversations[0].unreadCount, 1)
        XCTAssertEqual(conversations[0].latestMessage.id, threadA1.id)
        XCTAssertEqual(conversations[1].account, MailAccount.iCloud)
        XCTAssertEqual(conversations[1].messageCount, 1)
    }

    func testConversationSortsDatedMessagesNewestFirst() {
        let oldDate = Date(timeIntervalSince1970: 1_000)
        let newDate = Date(timeIntervalSince1970: 3_000)
        let middleDate = Date(timeIntervalSince1970: 2_000)
        let older = MailMessage(threadID: "dated", sender: "Alex", subject: "Old", preview: "Old", timeLabel: "09:00", sentAt: oldDate, account: .gmail, initials: "A", category: "Personal")
        let newest = MailMessage(threadID: "dated", sender: "Alex", subject: "New", preview: "New", timeLabel: "11:00", sentAt: newDate, account: .gmail, initials: "A", category: "Personal")
        let middle = MailMessage(threadID: "dated", sender: "Alex", subject: "Middle", preview: "Middle", timeLabel: "10:00", sentAt: middleDate, account: .gmail, initials: "A", category: "Personal")

        let conversation = MailConversation(messages: [older, newest, middle])!

        XCTAssertEqual(conversation.messages.map(\.id), [newest.id, middle.id, older.id])
        XCTAssertEqual(conversation.latestMessage.id, newest.id)
    }

    func testUndatedMessagesKeepTheirRelativeOrderAfterDatedMessages() {
        let dated = MailMessage(threadID: "mixed", sender: "Alex", subject: "Dated", preview: "Dated", timeLabel: "10:00", sentAt: Date(timeIntervalSince1970: 2_000), account: .gmail, initials: "A", category: "Personal")
        let undatedFirst = MailMessage(threadID: "mixed", sender: "Alex", subject: "Undated 1", preview: "One", timeLabel: "Yesterday", account: .gmail, initials: "A", category: "Personal")
        let undatedSecond = MailMessage(threadID: "mixed", sender: "Alex", subject: "Undated 2", preview: "Two", timeLabel: "Monday", account: .gmail, initials: "A", category: "Personal")

        let conversation = MailConversation(messages: [undatedFirst, dated, undatedSecond])!

        XCTAssertEqual(conversation.messages.map(\.id), [dated.id, undatedFirst.id, undatedSecond.id])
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

    func testReplyDraftUsesVerifiedSenderAddressWhenAvailable() {
        let message = MailMessage(threadID: "addressed", sender: "Morgan Lee", senderEmail: "morgan@example.com", subject: "Project update", preview: "Latest note", timeLabel: "09:30", account: .gmail, initials: "M", category: "Personal")
        let conversation = MailConversation(messages: [message])!
        let draft = MailReplyDraft(conversation: conversation, mode: .reply)

        XCTAssertEqual(draft.recipient, "Morgan Lee")
        XCTAssertEqual(draft.recipientEmail, "morgan@example.com")
        XCTAssertEqual(draft.recipientSummary, "Morgan Lee <morgan@example.com>")
    }

    func testReplyDraftDoesNotInventMissingSenderAddress() {
        let message = MailMessage(threadID: "no-address", sender: "Morgan", subject: "Project update", preview: "Latest note", timeLabel: "09:30", account: .gmail, initials: "M", category: "Personal")
        let conversation = MailConversation(messages: [message])!
        let draft = MailReplyDraft(conversation: conversation, mode: .reply)

        XCTAssertNil(draft.recipientEmail)
        XCTAssertEqual(draft.recipientSummary, "Morgan")
    }


    func testReplyAllIncludesKnownToAndCcRecipientsWithoutDuplicates() {
        let message = MailMessage(
            threadID: "reply-all",
            sender: "Morgan",
            senderEmail: "morgan@example.com",
            toRecipients: [
                MailAddress(name: "Alex", email: "alex@example.com"),
                MailAddress(name: "Morgan", email: "MORGAN@example.com")
            ],
            ccRecipients: [
                MailAddress(name: "Jamie", email: "jamie@example.com"),
                MailAddress(name: "Alex", email: "alex@example.com")
            ],
            subject: "Planning",
            preview: "Latest note",
            timeLabel: "09:30",
            account: .gmail,
            initials: "M",
            category: "Personal"
        )
        let conversation = MailConversation(messages: [message])!

        let reply = MailReplyDraft(conversation: conversation, mode: .reply)
        let replyAll = MailReplyDraft(conversation: conversation, mode: .replyAll)

        XCTAssertEqual(reply.recipients.map(\.email), ["morgan@example.com"])
        XCTAssertEqual(replyAll.recipients.map(\.email), [
            "morgan@example.com", "alex@example.com", "jamie@example.com"
        ])
        XCTAssertEqual(replyAll.recipientSummary,
            "Morgan <morgan@example.com>, Alex <alex@example.com>, Jamie <jamie@example.com>")
    }

    func testReplyAllExcludesConfiguredOwnAddressOnlyForMatchingAccount() {
        let message = MailMessage(
            threadID: "own-address",
            sender: "Morgan",
            senderEmail: "morgan@example.com",
            toRecipients: [
                MailAddress(name: "Niklas", email: "niklas@example.com"),
                MailAddress(name: "Alex", email: "alex@example.com")
            ],
            subject: "Planning",
            preview: "Latest note",
            timeLabel: "09:30",
            account: .gmail,
            initials: "M",
            category: "Personal"
        )
        let conversation = MailConversation(messages: [message])!

        let matchingIdentity = MailAccountIdentity(account: .gmail, emailAddress: " NIKLAS@example.com ")
        let otherAccountIdentity = MailAccountIdentity(account: .iCloud, emailAddress: "niklas@example.com")

        let filtered = MailReplyDraft(conversation: conversation, mode: .replyAll, identity: matchingIdentity)
        let unfiltered = MailReplyDraft(conversation: conversation, mode: .replyAll, identity: otherAccountIdentity)

        XCTAssertEqual(filtered.recipients.map(\.email), ["morgan@example.com", "alex@example.com"])
        XCTAssertEqual(unfiltered.recipients.map(\.email), ["morgan@example.com", "niklas@example.com", "alex@example.com"])
    }

    func testReplyDraftAddsReplyPrefixWhenMissing() {
        let message = MailMessage(threadID: "thread-8", sender: "Sam", subject: "Meeting notes", preview: "Notes", timeLabel: "11:00", account: .iCloud, initials: "S", category: "Personal")
        let conversation = MailConversation(messages: [message])!

        XCTAssertEqual(MailReplyDraft(conversation: conversation, mode: .reply).subject, "Re: Meeting notes")
    }

    func testEmailAddressValidationRejectsMalformedAddresses() {
        XCTAssertTrue(MailAddress.isValidEmailAddress("niklas@example.com"))
        XCTAssertTrue(MailAddress.isValidEmailAddress("  niklas.svensson+work@example.co.uk  "))
        XCTAssertFalse(MailAddress.isValidEmailAddress(""))
        XCTAssertFalse(MailAddress.isValidEmailAddress("niklas"))
        XCTAssertFalse(MailAddress.isValidEmailAddress("niklas@"))
        XCTAssertFalse(MailAddress.isValidEmailAddress("@example.com"))
        XCTAssertFalse(MailAddress.isValidEmailAddress("niklas@example"))
        XCTAssertFalse(MailAddress.isValidEmailAddress("niklas@@example.com"))
        XCTAssertFalse(MailAddress.isValidEmailAddress("niklas name@example.com"))
        XCTAssertFalse(MailAddress.isValidEmailAddress("niklas..name@example.com"))
    }

    func testAccountConnectionStoreCreatesBothDisconnectedAccounts() {
        let store = MailAccountConnectionStore()

        XCTAssertEqual(store.accounts.count, 2)
        XCTAssertEqual(store.connection(for: .iCloud).status, .notConfigured)
        XCTAssertEqual(store.connection(for: .gmail).status, .notConfigured)
        XCTAssertFalse(store.connection(for: .gmail).status.canSync)
    }

    func testAccountConnectionSeparatesReplyIdentityFromAuthentication() {
        let connection = MailAccountConnection(
            account: .gmail,
            emailAddress: "niklas@example.com",
            status: .disconnected
        )

        XCTAssertTrue(connection.hasValidReplyIdentity)
        XCTAssertFalse(connection.status.canSync)
    }

    func testAccountConnectionStoreUpdatesOnlyMatchingProvider() {
        var store = MailAccountConnectionStore()
        let connected = MailAccountConnection(
            account: .gmail,
            emailAddress: "niklas@gmail.com",
            status: .connected,
            lastSuccessfulSync: Date(timeIntervalSince1970: 10_000)
        )

        store.update(connected)

        XCTAssertEqual(store.connection(for: .gmail), connected)
        XCTAssertEqual(store.connection(for: .iCloud).status, .notConfigured)
        XCTAssertTrue(store.connection(for: .gmail).status.canSync)
    }

    func testAccountConnectionStoreCodableRoundTripContainsNoCredentials() throws {
        let store = MailAccountConnectionStore(accounts: [
            MailAccountConnection(account: .iCloud, emailAddress: "niklas@icloud.com", status: .disconnected),
            MailAccountConnection(account: .gmail, emailAddress: "niklas@gmail.com", status: .needsReauthentication)
        ])

        let data = try JSONEncoder().encode(store)
        let decoded = try JSONDecoder().decode(MailAccountConnectionStore.self, from: data)

        XCTAssertEqual(decoded, store)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("token"))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("password"))
    }

    func testSearchDoesNotMatchUnrelatedText() {
        XCTAssertFalse(makeMessage().matches(searchQuery: "airport"))
    }

    func testSnoozedMailCodableRoundTripPreservesMessageAndWakeDate() throws {
        let message = makeMessage()
        let wakeAt = Date(timeIntervalSince1970: 1_798_000_000)
        let snoozed = SnoozedMail(message: message, wakeAt: wakeAt)

        let data = try JSONEncoder().encode([snoozed])
        let decoded = try JSONDecoder().decode([SnoozedMail].self, from: data)

        XCTAssertEqual(decoded, [snoozed])
        XCTAssertEqual(decoded.first?.id, message.id)
        XCTAssertEqual(decoded.first?.wakeAt, wakeAt)
        XCTAssertEqual(decoded.first?.message, message)
    }
    func testApplyingICloudFlagsUpdatesOnlyServerOwnedState() {
        var message = MailMessage(providerMessageID: "42", sender: "Sender", subject: "Hello", preview: "Preview", timeLabel: "", account: .iCloud, initials: "S", isUnread: true, isFlagged: false, isVIP: true, needsReply: true, category: "Inbox")
        let other = MailMessage(providerMessageID: "7", sender: "Gmail", subject: "Other", preview: "Preview", timeLabel: "", account: .gmail, initials: "G", isUnread: true, category: "Inbox")
        let updated = MailMessage.applyingICloudFlags(existing: [message, other], flags: [ICloudMessageFlags(uid: "42", isUnread: false, isFlagged: true)])
        XCTAssertFalse(updated[0].isUnread)
        XCTAssertTrue(updated[0].isFlagged)
        XCTAssertTrue(updated[0].isVIP)
        XCTAssertTrue(updated[0].needsReply)
        XCTAssertEqual(updated[1], other)
    }

}
