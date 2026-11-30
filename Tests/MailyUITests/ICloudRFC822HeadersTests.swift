import XCTest
@testable import MailyUI

final class ICloudRFC822HeadersTests: XCTestCase {
    func testParsesCommonHeadersAndFoldedSubject() throws {
        let raw = """
        From: Ada Lovelace <ada@example.com>
        To: Niklas <niklas@example.com>, team@example.com
        Cc: Villemo <villemo@example.com>
        Subject: First line
         continued
        Message-ID: <message-123@example.com>
        Date: Mon, 30 Nov 2026 08:15:00 +0100

        """
        let headers = try ICloudRFC822Headers(data: Data(raw.utf8))

        XCTAssertEqual(headers.subject, "First line continued")
        XCTAssertEqual(headers.from, MailAddress(name: "Ada Lovelace", email: "ada@example.com"))
        XCTAssertEqual(headers.to.count, 2)
        XCTAssertEqual(headers.cc.first?.email, "villemo@example.com")
        XCTAssertEqual(headers.messageID, "<message-123@example.com>")
        XCTAssertNotNil(headers.date)
    }

    func testDecodesRFC2047Base64Subject() throws {
        let raw = "Subject: =?UTF-8?B?SMO2bGxv?=\r\n\r\n"
        let headers = try ICloudRFC822Headers(data: Data(raw.utf8))
        XCTAssertEqual(headers.subject, "Höllo")
    }

    func testHandlesEmptyOptionalHeaders() throws {
        let headers = try ICloudRFC822Headers(data: Data("\r\n".utf8))
        XCTAssertEqual(headers.subject, "")
        XCTAssertNil(headers.from)
        XCTAssertTrue(headers.to.isEmpty)
        XCTAssertTrue(headers.cc.isEmpty)
        XCTAssertNil(headers.messageID)
        XCTAssertNil(headers.date)
    }
}
