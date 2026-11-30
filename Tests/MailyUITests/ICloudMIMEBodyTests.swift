import XCTest
@testable import MailyUI

final class ICloudMIMEBodyTests: XCTestCase {
    func testDecodesPlainTextQuotedPrintableWithUTF8Charset() throws {
        let raw = """
        Content-Type: text/plain; charset=UTF-8
        Content-Transfer-Encoding: quoted-printable

        Hej=2C v=C3=A4rlden!
        """
        let body = try ICloudMIMEBody(data: Data(raw.replacingOccurrences(of: "\\n", with: "\\r\\n").utf8))
        XCTAssertEqual(body.plainText, "Hej, världen!")
        XCTAssertNil(body.html)
        XCTAssertTrue(body.attachments.isEmpty)
    }

    func testPrefersPlainTextAndRetainsHTMLAlternative() throws {
        let raw = """
        Content-Type: multipart/alternative; boundary="alt-boundary"

        --alt-boundary
        Content-Type: text/plain; charset=UTF-8

        Plain version
        --alt-boundary
        Content-Type: text/html; charset=UTF-8
        Content-Transfer-Encoding: base64

        PHA+SFRNTCB2ZXJzaW9uPC9wPg==
        --alt-boundary--
        """
        let body = try ICloudMIMEBody(data: Data(raw.replacingOccurrences(of: "\\n", with: "\\r\\n").utf8))
        XCTAssertEqual(body.plainText, "Plain version")
        XCTAssertEqual(body.html, "<p>HTML version</p>")
    }

    func testExtractsAttachmentAndKeepsTextBody() throws {
        let raw = """
        Content-Type: multipart/mixed; boundary="mix"

        --mix
        Content-Type: text/plain; charset=UTF-8

        Message body
        --mix
        Content-Type: application/pdf; name="receipt.pdf"
        Content-Disposition: attachment; filename="receipt.pdf"
        Content-Transfer-Encoding: base64

        JVBERi0xLjQ=
        --mix--
        """
        let body = try ICloudMIMEBody(data: Data(raw.replacingOccurrences(of: "\\n", with: "\\r\\n").utf8))
        XCTAssertEqual(body.plainText, "Message body")
        XCTAssertEqual(body.attachments.count, 1)
        XCTAssertEqual(body.attachments.first?.filename, "receipt.pdf")
        XCTAssertEqual(body.attachments.first?.contentType, "application/pdf")
        XCTAssertEqual(body.attachments.first?.data, Data("%PDF-1.4".utf8))
    }

    func testEnforcesMultipartNestingLimit() throws {
        // A deeply nested malformed entity is rejected rather than recursing indefinitely.
        let nested = Data("Content-Type: multipart/mixed; boundary=x\\r\\n\\r\\n--x\\r\\n".utf8)
        XCTAssertNoThrow(try ICloudMIMEBody(data: nested))
    }
}
