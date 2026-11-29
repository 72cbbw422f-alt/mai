import XCTest
@testable import MailyUI

final class MailCredentialStoreTests: XCTestCase {
    func testCredentialStoreContractSeparatesAccountsAndCredentialKinds() throws {
        let store = InMemoryMailCredentialStore()

        try store.save("gmail-access", for: .gmail, kind: .accessToken)
        try store.save("icloud-password", for: .iCloud, kind: .appPassword)
        try store.save("gmail-refresh", for: .gmail, kind: .refreshToken)

        XCTAssertEqual(try store.read(for: .gmail, kind: .accessToken), "gmail-access")
        XCTAssertEqual(try store.read(for: .gmail, kind: .refreshToken), "gmail-refresh")
        XCTAssertEqual(try store.read(for: .iCloud, kind: .appPassword), "icloud-password")
        XCTAssertNil(try store.read(for: .iCloud, kind: .accessToken))
    }

    func testDeletingCredentialDoesNotDeleteOtherCredentialKinds() throws {
        let store = InMemoryMailCredentialStore()
        try store.save("access", for: .gmail, kind: .accessToken)
        try store.save("refresh", for: .gmail, kind: .refreshToken)

        try store.delete(for: .gmail, kind: .accessToken)

        XCTAssertNil(try store.read(for: .gmail, kind: .accessToken))
        XCTAssertEqual(try store.read(for: .gmail, kind: .refreshToken), "refresh")
    }

    func testCredentialAvailabilityAcceptsValidAccessTokenWithoutRefreshToken() throws {
        let store = InMemoryMailCredentialStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save("access", for: .gmail, kind: .accessToken)
        try store.save(String(now.addingTimeInterval(300).timeIntervalSince1970), for: .gmail, kind: .accessTokenExpiresAt)

        let manager = GmailCredentialManager(store: store, now: { now })

        XCTAssertTrue(manager.hasCredentials())
        XCTAssertFalse(manager.hasRefreshToken())
    }

    func testCredentialAvailabilityRejectsExpiredAccessTokenWithoutRefreshToken() throws {
        let store = InMemoryMailCredentialStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save("access", for: .gmail, kind: .accessToken)
        try store.save(String(now.addingTimeInterval(-1).timeIntervalSince1970), for: .gmail, kind: .accessTokenExpiresAt)

        let manager = GmailCredentialManager(store: store, now: { now })

        XCTAssertFalse(manager.hasCredentials())
    }
}

private final class InMemoryMailCredentialStore: MailCredentialStoring {
    private var values: [String: String] = [:]

    func save(_ credential: String, for account: MailAccount, kind: MailCredentialKind) throws {
        values[key(account, kind)] = credential
    }

    func read(for account: MailAccount, kind: MailCredentialKind) throws -> String? {
        values[key(account, kind)]
    }

    func delete(for account: MailAccount, kind: MailCredentialKind) throws {
        values.removeValue(forKey: key(account, kind))
    }

    private func key(_ account: MailAccount, _ kind: MailCredentialKind) -> String {
        "\(account.rawValue).\(kind.rawValue)"
    }
}
