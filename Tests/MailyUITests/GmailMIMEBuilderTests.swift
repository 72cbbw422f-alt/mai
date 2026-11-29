import XCTest
@testable import MailyUI

final class GmailMIMEBuilderTests: XCTestCase {
    func testBuildsUTF8MessageWithToCcSubjectAndBase64Body() throws {
        let message = MailOutgoingMessage(
            account: .gmail,
            to: [MailAddress(name: "Anna", email: "anna@example.com")],
            cc: [MailAddress(name: "Bo", email: "bo@example.com")],
            subject: "Möte på fredag",
            body: "Hej Anna!\nVi ses på fredag.",
            inReplyToThreadID: "thread-123",
            inReplyToMessageID: "<original@example.com>"
        )

        let raw = try GmailMIMEBuilder.rawMessage(from: message)
        let normalized = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4)
        let data = try XCTUnwrap(Data(base64Encoded: padded))
        let mime = try XCTUnwrap(String(data: data, encoding: .utf8))

        XCTAssertTrue(mime.contains("To: Anna <anna@example.com>"))
        XCTAssertTrue(mime.contains("Cc: Bo <bo@example.com>"))
        XCTAssertTrue(mime.contains("In-Reply-To: <original@example.com>"))
        XCTAssertTrue(mime.contains("References: <original@example.com>"))
        XCTAssertTrue(mime.contains("Subject: =?UTF-8?B?"))
        XCTAssertTrue(mime.contains("Content-Type: text/plain; charset=UTF-8"))
        XCTAssertTrue(mime.contains("Content-Transfer-Encoding: base64"))
        XCTAssertTrue(mime.contains(Data("Hej Anna!\nVi ses på fredag.".utf8).base64EncodedString()))
    }

    func testRejectsMissingRecipientsAndHeaderInjection() {
        let noRecipient = MailOutgoingMessage(
            account: .gmail, to: [], subject: "Hello", body: "Body"
        )
        XCTAssertThrowsError(try GmailMIMEBuilder.rawMessage(from: noRecipient))

        let injectedSubject = MailOutgoingMessage(
            account: .gmail,
            to: [MailAddress(name: "", email: "a@example.com")],
            subject: "Hello\r\nBcc: victim@example.com",
            body: "Body"
        )
        XCTAssertThrowsError(try GmailMIMEBuilder.rawMessage(from: injectedSubject))

        let injectedAddress = MailOutgoingMessage(
            account: .gmail,
            to: [MailAddress(name: "", email: "a@example.com\r\nBcc: victim@example.com")],
            subject: "Hello",
            body: "Body"
        )
        XCTAssertThrowsError(try GmailMIMEBuilder.rawMessage(from: injectedAddress))
    }

    func testRejectsNonGmailAccountUntilAnotherProviderExists() {
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [MailAddress(name: "", email: "a@example.com")],
            subject: "Hello",
            body: "Body"
        )
        XCTAssertThrowsError(try GmailMIMEBuilder.rawMessage(from: message))
    }
}
