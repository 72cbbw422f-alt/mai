import XCTest
@testable import MailyUI

final class GmailRefreshTests: XCTestCase {
    func testRefreshKeepsStableLocalIdentityAndWorkflowFlags() {
        let stableID = UUID()
        let existing = MailMessage(
            id: stableID,
            providerMessageID: "gmail-123",
            sender: "Old sender name",
            subject: "Old subject",
            preview: "Old preview",
            timeLabel: "Yesterday",
            account: .gmail,
            initials: "OS",
            isVIP: true,
            needsReply: true,
            isWaitingForReply: true,
            isToDo: true,
            category: "Inbox"
        )
        let fetched = MailMessage(
            providerMessageID: "gmail-123",
            sender: "Updated sender",
            subject: "Updated subject",
            preview: "Updated preview",
            bodyText: "New body",
            timeLabel: "09:00",
            account: .gmail,
            initials: "US",
            isUnread: false,
            isImportant: true,
            isFlagged: true,
            category: "Updates"
        )

        let result = MailMessage.reconcilingProviderRefresh(
            existing: [existing],
            fetched: [fetched],
            account: .gmail
        )

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].id, stableID)
        XCTAssertEqual(result[0].providerMessageID, "gmail-123")
        XCTAssertEqual(result[0].sender, "Updated sender")
        XCTAssertEqual(result[0].subject, "Updated subject")
        XCTAssertEqual(result[0].bodyText, "New body")
        XCTAssertFalse(result[0].isUnread)
        XCTAssertTrue(result[0].isImportant)
        XCTAssertTrue(result[0].isFlagged)
        XCTAssertTrue(result[0].isVIP)
        XCTAssertTrue(result[0].needsReply)
        XCTAssertTrue(result[0].isWaitingForReply)
        XCTAssertTrue(result[0].isToDo)
    }

    func testRefreshDoesNotReuseIdentityAcrossAccountsOrMissingProviderIDs() {
        let otherAccount = MailMessage(
            providerMessageID: "same-id",
            sender: "iCloud",
            subject: "iCloud",
            preview: "",
            timeLabel: "",
            account: .iCloud,
            initials: "I",
            category: "Inbox"
        )
        let fetched = MailMessage(
            providerMessageID: "same-id",
            sender: "Gmail",
            subject: "Gmail",
            preview: "",
            timeLabel: "",
            account: .gmail,
            initials: "G",
            category: "Inbox"
        )

        let result = MailMessage.reconcilingProviderRefresh(
            existing: [otherAccount],
            fetched: [fetched],
            account: .gmail
        )

        XCTAssertNotEqual(result[0].id, otherAccount.id)
        XCTAssertEqual(result[0].sender, "Gmail")
    }
}
