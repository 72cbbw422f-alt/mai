import XCTest
@testable import MailyUI

final class ICloudSMTPClientTests: XCTestCase {
    func testSendsOnlyAfterSuccessfulSTARTTLSAndAuthentication() async throws {
        let transport = MockICloudSMTPTransport(lines: [
            "220 smtp.mail.me.com ready",
            "250-smtp.mail.me.com",
            "250-STARTTLS",
            "250 AUTH LOGIN",
            "220 Begin TLS",
            "250-smtp.mail.me.com",
            "250 AUTH LOGIN",
            "334 VXNlcm5hbWU6",
            "334 UGFzc3dvcmQ6",
            "235 2.7.0 Authentication successful",
            "250 2.1.0 Sender OK",
            "250 2.1.5 Recipient OK",
            "354 End data with <CR><LF>.<CR><LF>",
            "250 2.0.0 Message accepted",
            "221 2.0.0 Bye"
        ])
        let config = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [MailAddress(name: "Friend", email: "friend@example.com")],
            subject: "Hello",
            body: "A message from Maily"
        )

        try await ICloudSMTPClient(transport: transport).send(
            configuration: config,
            appPassword: "app-password",
            message: message
        )

        let snapshot = transport.snapshot()
        XCTAssertTrue(snapshot.didStartTLS)
        XCTAssertTrue(snapshot.didClose)
        XCTAssertEqual(snapshot.host, ICloudMailConfiguration.smtpHost)
        XCTAssertEqual(snapshot.port, ICloudMailConfiguration.smtpPort)
        XCTAssertEqual(snapshot.sent.filter { $0.hasPrefix("EHLO") }.count, 2)
        let authIndex = try XCTUnwrap(snapshot.sent.firstIndex(of: "AUTH LOGIN\r\n"))
        let tlsIndex = try XCTUnwrap(snapshot.events.firstIndex(of: "STARTTLS"))
        let authEventIndex = try XCTUnwrap(snapshot.events.firstIndex(of: "AUTH"))
        XCTAssertLessThan(tlsIndex, authEventIndex)
        XCTAssertEqual(snapshot.sent[authIndex], "AUTH LOGIN\r\n")
        XCTAssertTrue(snapshot.sent.contains { $0.contains("MAIL FROM:<user@icloud.com>") })
        XCTAssertTrue(snapshot.sent.contains { $0.contains("RCPT TO:<friend@example.com>") })
        XCTAssertTrue(snapshot.sent.contains { $0.contains("Subject: Hello") })
        XCTAssertTrue(snapshot.sent.contains { $0.contains("From: user@icloud.com") })
    }

    func testDoesNotSendCredentialsWhenSTARTTLSIsRejected() async throws {
        let transport = MockICloudSMTPTransport(lines: [
            "220 smtp.mail.me.com ready",
            "250 smtp.mail.me.com",
            "454 TLS not available"
        ])
        let config = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [MailAddress(name: "", email: "friend@example.com")],
            subject: "Hello",
            body: "Body"
        )

        do {
            try await ICloudSMTPClient(transport: transport).send(
                configuration: config,
                appPassword: "secret",
                message: message
            )
            XCTFail("Expected STARTTLS rejection")
        } catch {
            XCTAssertEqual(error as? ICloudSMTPError, .serverRejectedCommand)
        }

        let snapshot = transport.snapshot()
        XCTAssertFalse(snapshot.didStartTLS)
        XCTAssertFalse(snapshot.sent.contains("AUTH LOGIN\r\n"))
        XCTAssertFalse(snapshot.sent.contains { $0.contains("secret") })
        XCTAssertTrue(snapshot.didClose)
    }

    func testRejectsWrongAccountAndHeaderInjectionBeforeConnecting() async throws {
        let transport = MockICloudSMTPTransport(lines: [])
        let config = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        let wrongAccount = MailOutgoingMessage(
            account: .gmail,
            to: [MailAddress(name: "", email: "friend@example.com")],
            subject: "Hello",
            body: "Body"
        )

        do {
            try await ICloudSMTPClient(transport: transport).send(
                configuration: config,
                appPassword: "secret",
                message: wrongAccount
            )
            XCTFail("Expected invalid message")
        } catch {
            XCTAssertEqual(error as? ICloudSMTPError, .invalidMessage)
        }
        XCTAssertNil(transport.snapshot().host)
    }

    func testAllowsCCOnlyMessage() async throws {
        let transport = MockICloudSMTPTransport(lines: [
            "220 smtp.mail.me.com ready",
            "250 smtp.mail.me.com",
            "220 Begin TLS",
            "250 smtp.mail.me.com",
            "334 VXNlcm5hbWU6",
            "334 UGFzc3dvcmQ6",
            "235 Authentication successful",
            "250 Sender OK",
            "250 Recipient OK",
            "354 Send data",
            "250 Message accepted",
            "221 Bye"
        ])
        let config = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [],
            cc: [MailAddress(name: "Copy", email: "copy@example.com")],
            subject: "CC only",
            body: "A copy"
        )

        try await ICloudSMTPClient(transport: transport).send(
            configuration: config,
            appPassword: "app-password",
            message: message
        )

        let snapshot = transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains { $0.contains("RCPT TO:<copy@example.com>") })
        XCTAssertTrue(snapshot.sent.contains { $0.contains("Cc: Copy <copy@example.com>") })
    }


    func testIncludesReplyThreadingHeadersInMIMEData() async throws {
        let transport = MockICloudSMTPTransport(lines: [
            "220 smtp.mail.me.com ready",
            "250 smtp.mail.me.com",
            "220 Begin TLS",
            "250 smtp.mail.me.com",
            "334 VXNlcm5hbWU6",
            "334 UGFzc3dvcmQ6",
            "235 Authentication successful",
            "250 Sender OK",
            "250 Recipient OK",
            "354 Send data",
            "250 Message accepted",
            "221 Bye"
        ])
        let config = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [MailAddress(name: "Friend", email: "friend@example.com")],
            subject: "Re: Hello",
            body: "A reply",
            inReplyToMessageID: "<original-message@example.com>"
        )

        try await ICloudSMTPClient(transport: transport).send(
            configuration: config,
            appPassword: "app-password",
            message: message
        )

        let dataCommand = try XCTUnwrap(transport.snapshot().sent.first {
            $0.contains("In-Reply-To:") && $0.contains("References:")
        })
        XCTAssertTrue(dataCommand.contains("In-Reply-To: <original-message@example.com>"))
        XCTAssertTrue(dataCommand.contains("References: <original-message@example.com>"))
    }

    func testRejectsUnsafeReplyMessageIDBeforeConnecting() async throws {
        let transport = MockICloudSMTPTransport(lines: [])
        let config = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        let message = MailOutgoingMessage(
            account: .iCloud,
            to: [MailAddress(name: "", email: "friend@example.com")],
            subject: "Re: Hello",
            body: "A reply",
            inReplyToMessageID: "<message@example.com>\\r\\nBcc: attacker@example.com"
        )

        do {
            try await ICloudSMTPClient(transport: transport).send(
                configuration: config,
                appPassword: "app-password",
                message: message
            )
            XCTFail("Expected unsafe Message-ID to be rejected")
        } catch {
            XCTAssertEqual(error as? ICloudSMTPError, .invalidMessage)
        }

        XCTAssertNil(transport.snapshot().host)
        XCTAssertTrue(transport.snapshot().sent.isEmpty)
    }

}

private final class MockICloudSMTPTransport: ICloudSMTPLineTransport, @unchecked Sendable {
    struct Snapshot {
        let host: String?
        let port: Int?
        let sent: [String]
        let events: [String]
        let didStartTLS: Bool
        let didClose: Bool
    }

    private let lock = NSLock()
    private var lines: [String]
    private var sent: [String] = []
    private var events: [String] = []
    private var host: String?
    private var port: Int?
    private var didStartTLS = false
    private var didClose = false

    init(lines: [String]) {
        self.lines = lines
    }

    func connect(host: String, port: Int) async throws {
        lock.lock()
        self.host = host
        self.port = port
        events.append("CONNECT")
        lock.unlock()
    }

    func startTLS() async throws {
        lock.lock()
        didStartTLS = true
        events.append("STARTTLS")
        lock.unlock()
    }

    func send(_ data: String) async throws {
        lock.lock()
        sent.append(data)
        if data == "AUTH LOGIN\r\n" { events.append("AUTH") }
        lock.unlock()
    }

    func readLine() async throws -> String {
        lock.lock()
        defer { lock.unlock() }
        guard !lines.isEmpty else { throw ICloudSMTPError.malformedResponse }
        return lines.removeFirst()
    }

    func close() async {
        lock.lock()
        didClose = true
        events.append("CLOSE")
        lock.unlock()
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return Snapshot(
            host: host,
            port: port,
            sent: sent,
            events: events,
            didStartTLS: didStartTLS,
            didClose: didClose
        )
    }
}
