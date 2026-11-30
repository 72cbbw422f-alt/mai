import XCTest
@testable import MailyUI

final class ICloudSMTPProtocolTests: XCTestCase {
    func testEncodesSMTPHandshakeAndAuthenticationCommands() throws {
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.ehlo(hostname: "maily.local")), "EHLO maily.local\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.startTLS), "STARTTLS\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.authLogin), "AUTH LOGIN\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.authUsername("user@icloud.com")), "dXNlckBpY2xvdWQuY29t\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.authPassword("app-password")), "YXBwLXBhc3N3b3Jk\r\n")
    }

    func testEncodesEnvelopeCommandsAndQuit() throws {
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.mailFrom("user@icloud.com")), "MAIL FROM:<user@icloud.com>\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.recipient("friend@example.com")), "RCPT TO:<friend@example.com>\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.data), "DATA\r\n")
        XCTAssertEqual(try ICloudSMTPProtocol.encode(.quit), "QUIT\r\n")
    }

    func testRejectsUnsafeAuthenticationAndAddressValues() {
        XCTAssertThrowsError(try ICloudSMTPProtocol.encode(.ehlo(hostname: "host\r\nQUIT")))
        XCTAssertThrowsError(try ICloudSMTPProtocol.encode(.authUsername("user\r\nQUIT")))
        XCTAssertThrowsError(try ICloudSMTPProtocol.encode(.authPassword("secret\nQUIT")))
        XCTAssertThrowsError(try ICloudSMTPProtocol.encode(.mailFrom("not-an-address")))
        XCTAssertThrowsError(try ICloudSMTPProtocol.encode(.recipient("friend@example.com\r\nDATA")))
    }

    func testDotStuffsMessageAndAddsSMTPTerminator() throws {
        let message = "Subject: hello\r\n\r\n.first\r\n..second"
        XCTAssertEqual(
            try ICloudSMTPProtocol.encode(.messageData(message)),
            "Subject: hello\r\n\r\n..first\r\n...second\r\n.\r\n"
        )
    }

    func testParsesSingleAndMultilineResponses() throws {
        XCTAssertEqual(
            try ICloudSMTPProtocol.parseResponse("220 smtp.example.com ready"),
            .init(code: 220, text: "smtp.example.com ready", isFinalLine: true)
        )
        XCTAssertEqual(
            try ICloudSMTPProtocol.parseResponse("250-smtp.example.com"),
            .init(code: 250, text: "smtp.example.com", isFinalLine: false)
        )
        XCTAssertEqual(
            try ICloudSMTPProtocol.parseResponse("250 STARTTLS"),
            .init(code: 250, text: "STARTTLS", isFinalLine: true)
        )
    }

    func testOnlyFinalLineCanCompleteExpectedResponse() throws {
        let continuation = try ICloudSMTPProtocol.parseResponse("250-AUTH LOGIN")
        let final = try ICloudSMTPProtocol.parseResponse("250 SIZE 10485760")
        XCTAssertFalse(ICloudSMTPProtocol.accepts(continuation, expectedCode: 250))
        XCTAssertTrue(ICloudSMTPProtocol.accepts(final, expectedCode: 250))
        XCTAssertFalse(ICloudSMTPProtocol.accepts(final, expectedCode: 220))
    }

    func testRejectsMalformedResponseLines() {
        XCTAssertThrowsError(try ICloudSMTPProtocol.parseResponse("OK ready"))
        XCTAssertThrowsError(try ICloudSMTPProtocol.parseResponse("25 STARTTLS"))
        XCTAssertThrowsError(try ICloudSMTPProtocol.parseResponse("250?STARTTLS"))
    }
}
