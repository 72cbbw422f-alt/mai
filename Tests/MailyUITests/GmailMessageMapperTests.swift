import XCTest
@testable import MailyUI

final class GmailMessageMapperTests: XCTestCase {
    func testMapsHeadersRecipientsLabelsAndTimestamp() throws {
        let json = """
        {
          "id": "gmail-message-123",
          "threadId": "thread-abc",
          "snippet": "A short preview",
          "internalDate": "1800000000000",
          "labelIds": ["INBOX", "UNREAD", "STARRED", "IMPORTANT", "CATEGORY_PROMOTIONS"],
          "payload": {
            "mimeType": "text/plain",
            "headers": [
              {"name": "From", "value": "Alex Example <alex@example.com>"},
              {"name": "To", "value": "Niklas <niklas@example.com>, Sam <sam@example.com>"},
              {"name": "Cc", "value": "Copy <copy@example.com>"},
              {"name": "Subject", "value": "A real subject"}
            ]
          }
        }
        """
        let message = try JSONDecoder().decode(GmailAPIMessage.self, from: Data(json.utf8))
        let mapped = GmailMessageMapper.map(message)

        XCTAssertEqual(mapped.providerMessageID, "gmail-message-123")
        XCTAssertEqual(mapped.threadID, "thread-abc")
        XCTAssertEqual(mapped.sender, "Alex Example")
        XCTAssertEqual(mapped.senderEmail, "alex@example.com")
        XCTAssertEqual(mapped.toRecipients.map(\.email), ["niklas@example.com", "sam@example.com"])
        XCTAssertEqual(mapped.ccRecipients.first?.email, "copy@example.com")
        XCTAssertEqual(mapped.subject, "A real subject")
        XCTAssertEqual(mapped.preview, "A short preview")
        XCTAssertEqual(mapped.sentAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertTrue(mapped.isUnread)
        XCTAssertTrue(mapped.isFlagged)
        XCTAssertTrue(mapped.isImportant)
        XCTAssertEqual(mapped.category, "Promotions")
    }

    func testRecipientParserKeepsCommasInsideQuotedDisplayNames() throws {
        let json = """
        {
          "id": "quoted-recipients",
          "payload": {
            "headers": [
              {"name": "From", "value": "Sender <sender@example.com>"},
              {"name": "To", "value": "\\"Doe, Jane\\" <jane@example.com>, \\"Team, Support\\" <support@example.com>, plain@example.com"}
            ]
          }
        }
        """
        let message = try JSONDecoder().decode(GmailAPIMessage.self, from: Data(json.utf8))
        let mapped = GmailMessageMapper.map(message)

        XCTAssertEqual(mapped.toRecipients.map(\\.email), [
            "jane@example.com",
            "support@example.com",
            "plain@example.com"
        ])
        XCTAssertEqual(mapped.toRecipients.map(\\.name), ["Doe, Jane", "Team, Support", "plain@example.com"])
    }

    func testMissingHeadersUseSafeFallbacks() throws {
        let json = """
        {"id":"message-1","snippet":"Preview","payload":{"headers":[]}}
        """
        let message = try JSONDecoder().decode(GmailAPIMessage.self, from: Data(json.utf8))
        let mapped = GmailMessageMapper.map(message)

        XCTAssertEqual(mapped.sender, "Unknown sender")
        XCTAssertEqual(mapped.subject, "(No subject)")
        XCTAssertEqual(mapped.preview, "Preview")
        XCTAssertFalse(mapped.isUnread)
    }

    func testDecodesPlainTextBodyFromBase64URLPayload() throws {
        let json = """
        {
          "id": "body-message",
          "snippet": "Body preview",
          "payload": {
            "mimeType": "multipart/alternative",
            "parts": [
              {"mimeType": "text/html", "body": {"data": "PHA-SGVsbG8gPGI-d29ybGQ8L2I-PC9wPg"}},
              {"mimeType": "text/plain", "body": {"data": "SGVsbG8gZnJvbSBHbWFpbCE"}}
            ]
          }
        }
        """
        let message = try JSONDecoder().decode(GmailAPIMessage.self, from: Data(json.utf8))
        XCTAssertEqual(GmailMessageMapper.map(message).bodyText, "Hello from Gmail!")
    }

    func testHTMLFallbackPreservesParagraphsDecodesEntitiesAndDropsHiddenContent() throws {
        let json = """
        {
          "id": "html-message",
          "payload": {
            "mimeType": "text/html",
            "body": {
              "data": "PHA-SGVsbG8gJmFtcDsgJiMxNjk7IDxicj48c3Ryb25nPldvcmxkPC9zdHJvbmc-PC9wPjxzY3JpcHQ-YWxlcnQoJ2hpZGRlbicpPC9zY3JpcHQ-PHA-TmV4dCAmbmJzcDsgcGFyYWdyYXBoPC9wPg"
            }
          }
        }
        """
        let message = try JSONDecoder().decode(GmailAPIMessage.self, from: Data(json.utf8))
        XCTAssertEqual(
            GmailMessageMapper.map(message).bodyText,
            "Hello & ©\nWorld\nNext paragraph"
        )
    }

    func testProviderDeclaresReadOnlyCapabilitiesUntilSendingExists() {
        let provider = GmailProvider(
            configuration: GmailOAuthConfiguration(
                clientID: "test-client",
                redirectURI: URL(string: "app.maily.ios:/oauth2redirect")!
            )
        )

        XCTAssertEqual(provider.account, .gmail)
        XCTAssertTrue(provider.capabilities.supportsAuthorization)
        XCTAssertTrue(provider.capabilities.supportsFetching)
        XCTAssertFalse(provider.capabilities.supportsSending)
    }
}
