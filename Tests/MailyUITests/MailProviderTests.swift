import XCTest
@testable import MailyUI

final class MailProviderTests: XCTestCase {
    func testOutgoingMessagePreservesAccountAndRecipients() {
        let recipient = MailAddress(name: "Alex", email: "alex@example.com")
        let copy = MailAddress(name: "Sam", email: "sam@example.com")
        let message = MailOutgoingMessage(
            account: .gmail,
            to: [recipient],
            cc: [copy],
            subject: "Re: Planning",
            body: "Sounds good.",
            inReplyToThreadID: "thread-42"
        )

        XCTAssertEqual(message.account, .gmail)
        XCTAssertEqual(message.to, [recipient])
        XCTAssertEqual(message.cc, [copy])
        XCTAssertEqual(message.subject, "Re: Planning")
        XCTAssertEqual(message.body, "Sounds good.")
        XCTAssertEqual(message.inReplyToThreadID, "thread-42")
        XCTAssertTrue(message.hasRecipients)
    }

    func testOutgoingMessageWithoutRecipientsIsNotSendable() {
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [],
            subject: "A subject",
            body: "A body"
        )

        XCTAssertFalse(message.hasRecipients)
    }

    func testProviderCapabilitiesAreIndependent() {
        let capabilities = MailProviderCapabilities(
            supportsAuthorization: true,
            supportsFetching: true,
            supportsSending: false,
            supportsServerSideSearch: true,
            supportsUnsubscribe: false
        )

        XCTAssertTrue(capabilities.supportsAuthorization)
        XCTAssertTrue(capabilities.supportsFetching)
        XCTAssertFalse(capabilities.supportsSending)
        XCTAssertTrue(capabilities.supportsServerSideSearch)
        XCTAssertFalse(capabilities.supportsUnsubscribe)
    }

    func testAuthorizationResultTrimsEmailAddress() {
        let result = MailProviderAuthorization(emailAddress: "  user@example.com  ")
        XCTAssertEqual(result.emailAddress, "user@example.com")
    }
}
