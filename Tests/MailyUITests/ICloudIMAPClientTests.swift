import XCTest
@testable import MailyUI

final class ICloudIMAPClientTests: XCTestCase {
    func testAuthenticatesAndSelectsInboxOverConfiguredTLSEndpoint() async throws {
        let transport = FakeIMAPTransport(lines: [
            "* OK iCloud Mail ready",
            "* CAPABILITY IMAP4rev1 UIDPLUS",
            "M001 OK capability complete",
            "M002 OK login complete",
            "* 12 EXISTS",
            "M003 OK inbox selected"
        ])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")

        try await client.authenticate(configuration: configuration, appPassword: "app-password")

        let snapshot = await transport.snapshot()
        XCTAssertEqual(snapshot.host, ICloudMailConfiguration.imapHost)
        XCTAssertEqual(snapshot.port, ICloudMailConfiguration.imapPort)
        XCTAssertTrue(snapshot.sent.contains("M001 CAPABILITY\r\n"))
        XCTAssertTrue(snapshot.sent.contains("M002 LOGIN \"user@icloud.com\" \"app-password\"\r\n"))
        XCTAssertTrue(snapshot.sent.contains("M003 SELECT INBOX\r\n"))
        XCTAssertFalse(snapshot.closed)
    }

    func testFetchesInboxUIDsAfterAuthentication() async throws {
        let transport = FakeIMAPTransport(lines: [
            "* OK iCloud Mail ready",
            "* CAPABILITY IMAP4rev1",
            "M001 OK capability complete",
            "M002 OK login complete",
            "M003 OK inbox selected",
            "* SEARCH 4 8 15",
            "M005 OK search complete"
        ])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        try await client.authenticate(configuration: configuration, appPassword: "app-password")

        let uids = try await client.fetchInboxUIDs()
        XCTAssertEqual(uids, ["4", "8", "15"])
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains("M005 UID SEARCH ALL\r\n"))
    }

    func testFetchesInboxFlags() async throws {
        let transport = FakeIMAPTransport(lines: ["* OK iCloud Mail ready", "* CAPABILITY IMAP4rev1", "M001 OK capability complete", "M002 OK login complete", "M003 OK inbox selected", #"* 12 FETCH (UID 4 FLAGS (\Seen))"#, #"* 13 FETCH (UID 8 FLAGS (\Flagged))"#, "M007 OK flags complete"])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        try await client.authenticate(configuration: configuration, appPassword: "app-password")
        let flags = try await client.fetchInboxFlags()
        XCTAssertEqual(flags, [ICloudMessageFlags(uid: "4", isUnread: false, isFlagged: false), ICloudMessageFlags(uid: "8", isUnread: true, isFlagged: true)])
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains("M007 UID FETCH 1:* (UID FLAGS)\r\n"))
    }

    func testFetchesTargetedFlagsInBoundedBatches() async throws {
        var lines = [
            "* OK iCloud Mail ready",
            "* CAPABILITY IMAP4rev1",
            "M001 OK capability complete",
            "M002 OK login complete",
            "M003 OK inbox selected"
        ]
        lines.append("* 1 FETCH (UID 1 FLAGS ())")
        lines.append("M007-0 OK flags batch complete")
        lines.append("* 2 FETCH (UID 201 FLAGS (\\\\Seen))")
        lines.append("M007-1 OK flags batch complete")

        let transport = FakeIMAPTransport(lines: lines)
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        try await client.authenticate(configuration: configuration, appPassword: "app-password")

        let uids = (1...201).map(String.init)
        let flags = try await client.fetchInboxFlags(uids: uids)

        XCTAssertEqual(flags.map(\.uid), ["1", "201"])
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains("M007-0 UID FETCH " + (1...200).map(String.init).joined(separator: ",") + " (UID FLAGS)\r\n"))
        XCTAssertTrue(snapshot.sent.contains("M007-1 UID FETCH 201 (UID FLAGS)\r\n"))
    }

    func testStoresServerReadAndFlagState() async throws {
        let transport = FakeIMAPTransport(lines: ["* OK iCloud Mail ready", "* CAPABILITY IMAP4rev1", "M001 OK capability complete", "M002 OK login complete", "M003 OK inbox selected", "M008 OK store complete"])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        try await client.authenticate(configuration: configuration, appPassword: "app-password")
        try await client.setFlag(uid: "42", flag: .seen, enabled: true)
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains("M008 UID STORE 42 +FLAGS.SILENT (\\Seen)\r\n"))
    }

    func testFetchesMessageHeadersAndBodyAsExactLiteralBytes() async throws {
        let payload = Data("Hello\r\nworld – åäö".utf8)
        let transport = FakeIMAPTransport(lines: [
            "* OK iCloud Mail ready",
            "* CAPABILITY IMAP4rev1",
            "M001 OK capability complete",
            "M002 OK login complete",
            "M003 OK inbox selected",
            "* 4 FETCH (UID 4 BODY[HEADER] {18}",
            "BODY[TEXT] {\(payload.count)}",
            ")",
            "M006 OK fetch complete"
        ], literals: [Data("Subject: Hello\r\n\r\n".utf8), payload])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        try await client.authenticate(configuration: configuration, appPassword: "app-password")

        let parts = try await client.fetchMessageParts(uid: "4")
        XCTAssertEqual(parts.headers, Data("Subject: Hello\r\n\r\n".utf8))
        XCTAssertEqual(parts.body, payload)
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains("M006 UID FETCH 4 (UID ENVELOPE BODY.PEEK[HEADER] BODY.PEEK[TEXT])\r\n"))
    }

    func testRejectedLoginIsReportedAsAuthenticationFailureAndClosesTransport() async throws {
        let transport = FakeIMAPTransport(lines: [
            "* OK iCloud Mail ready",
            "* CAPABILITY IMAP4rev1",
            "M001 OK capability complete",
            "M002 NO authentication failed"
        ])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")

        do {
            try await client.authenticate(configuration: configuration, appPassword: "wrong")
            XCTFail("Expected authentication to fail")
        } catch {
            XCTAssertEqual(error as? ICloudIMAPError, .authenticationRejected)
        }

        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.closed)
    }

    func testMissingPasswordDoesNotOpenTransport() async throws {
        let transport = FakeIMAPTransport(lines: [])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")

        do {
            try await client.authenticate(configuration: configuration, appPassword: "")
            XCTFail("Expected empty password to fail")
        } catch {
            XCTAssertEqual(error as? ICloudIMAPError, .authenticationRejected)
        }

        let snapshot = await transport.snapshot()
        XCTAssertNil(snapshot.host)
        XCTAssertTrue(snapshot.sent.isEmpty)
    }
}

private actor FakeIMAPTransport: ICloudIMAPLineTransport {
    private var lines: [String]
    private var literals: [Data]
    private var sent: [String] = []
    private var host: String?
    private var port: Int?
    private var closed = false

    init(lines: [String], literals: [Data] = []) {
        self.lines = lines
        self.literals = literals
    }

    func connect(host: String, port: Int) async throws {
        self.host = host
        self.port = port
    }

    func send(_ data: String) async throws {
        sent.append(data)
    }

    func readLine() async throws -> String {
        guard !lines.isEmpty else { throw ICloudIMAPError.malformedResponse }
        return lines.removeFirst()
    }

    func readBytes(count: Int) async throws -> Data {
        guard !literals.isEmpty else { throw ICloudIMAPError.malformedResponse }
        let data = literals.removeFirst()
        guard data.count == count else { throw ICloudIMAPError.malformedResponse }
        return data
    }

    func close() async {
        closed = true
    }

    func snapshot() -> (host: String?, port: Int?, sent: [String], closed: Bool) {
        (host, port, sent, closed)
    }

    func testFetchesOnlyUIDsAfterKnownHighWaterMark() async throws {
        let transport = FakeIMAPTransport(lines: [
            "* OK iCloud Mail ready",
            "* CAPABILITY IMAP4rev1",
            "M001 OK capability complete",
            "M002 OK login complete",
            "M003 OK inbox selected",
            "* SEARCH 501 502 503",
            "M005 OK search complete"
        ])
        let client = ICloudIMAPClient(transport: transport)
        let configuration = try ICloudMailConfiguration(emailAddress: "user@icloud.com")
        try await client.authenticate(configuration: configuration, appPassword: "app-password")

        let uids = try await client.fetchInboxUIDs(after: "500")

        XCTAssertEqual(uids, ["501", "502", "503"])
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.contains("M005 UID SEARCH UID 501:*\r\n"))
    }

    func testIncrementalUIDSearchRejectsInvalidHighWaterMarkBeforeSending() async throws {
        let transport = FakeIMAPTransport(lines: [])
        let client = ICloudIMAPClient(transport: transport)
        do {
            _ = try await client.fetchInboxUIDs(after: "invalid")
            XCTFail("Expected invalid UID to fail")
        } catch {
            XCTAssertEqual(error as? ICloudIMAPError, .invalidCommand)
        }
        let snapshot = await transport.snapshot()
        XCTAssertTrue(snapshot.sent.isEmpty)
    }
}
