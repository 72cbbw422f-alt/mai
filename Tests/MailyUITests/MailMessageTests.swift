import XCTest
@testable import MailyUI

final class MailMessageTests: XCTestCase {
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
            category: "Personal"
        )

        XCTAssertTrue(message.isUnread)
        XCTAssertTrue(message.isImportant)
        XCTAssertTrue(message.isFlagged)
        XCTAssertEqual(message.account, .iCloud)
    }
}
