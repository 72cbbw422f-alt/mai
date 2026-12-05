import XCTest
@testable import MailyUI

final class MailboxCacheTests: XCTestCase {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MailyMailboxCacheTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func message(
        account: MailAccount = .iCloud,
        providerID: String? = "uid-42",
        subject: String = "Persisted subject"
    ) -> MailMessage {
        MailMessage(
            providerMessageID: providerID,
            sender: "Sender",
            subject: subject,
            preview: "Preview",
            bodyText: "Private body",
            timeLabel: "Today",
            sentAt: Date(timeIntervalSince1970: 1_700_000_000),
            account: account,
            initials: "S",
            category: "Personal"
        )
    }

    func testRoundTripsProviderMessagesAndKeepsAccountFilesSeparate() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = MailboxCache(directoryURL: directory)
        let iCloud = message()
        let gmail = message(account: .gmail, providerID: "gmail-9", subject: "Gmail subject")

        try cache.save([iCloud, gmail], account: .iCloud)
        try cache.save([iCloud, gmail], account: .gmail)

        XCTAssertEqual(try cache.load(account: .iCloud), [iCloud])
        XCTAssertEqual(try cache.load(account: .gmail), [gmail])
    }

    func testDoesNotPersistPreviewRowsWithoutProviderIdentifiers() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = MailboxCache(directoryURL: directory)

        try cache.save([message(), message(providerID: nil)], account: .iCloud)

        XCTAssertEqual(try cache.load(account: .iCloud).count, 1)
    }

    func testMissingCacheReturnsEmptyAndRemoveClearsAccountOnly() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = MailboxCache(directoryURL: directory)

        XCTAssertTrue(try cache.load(account: .iCloud).isEmpty)
        try cache.save([message()], account: .iCloud)
        try cache.save([message(account: .gmail, providerID: "g-1")], account: .gmail)
        try cache.remove(account: .iCloud)

        XCTAssertTrue(try cache.load(account: .iCloud).isEmpty)
        XCTAssertEqual(try cache.load(account: .gmail).count, 1)
    }

    func testCorruptCacheThrowsInsteadOfSilentlyReplacingMailbox() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = MailboxCache(directoryURL: directory)
        let mailbox = directory.appendingPathComponent("icloud-ZGVmYXVsdA", isDirectory: true)
        try FileManager.default.createDirectory(at: mailbox, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: mailbox.appendingPathComponent("shard-a.json"))

        XCTAssertThrowsError(try cache.load(account: .iCloud))
    }

    func testSeparatesDifferentIdentitiesForTheSameProvider() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = MailboxCache(directoryURL: directory)
        let first = message(subject: "First mailbox")
        let second = message(providerID: "uid-77", subject: "Second mailbox")

        try cache.save([first], account: .iCloud, identity: "first@icloud.com")
        try cache.save([second], account: .iCloud, identity: "second@icloud.com")

        XCTAssertEqual(try cache.load(account: .iCloud, identity: "first@icloud.com"), [first])
        XCTAssertEqual(try cache.load(account: .iCloud, identity: "second@icloud.com"), [second])
    }

    func testReconcilesRemovedMessagesAcrossStableShards() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = MailboxCache(directoryURL: directory)
        let first = message(subject: "Keep")
        let second = message(providerID: "uid-77", subject: "Remove")

        try cache.save([first, second], account: .iCloud)
        try cache.save([first], account: .iCloud)

        XCTAssertEqual(try cache.load(account: .iCloud), [first])
    }
}
