import XCTest
@testable import MailyUI

final class GmailCredentialManagerTests: XCTestCase {
    func testSaveStoresAccessRefreshAndExpirySeparately() throws {
        let store = InMemoryCredentialStore()
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let manager = GmailCredentialManager(store: store, now: { fixedNow })
        let response = GmailOAuthTokenResponse(
            accessToken: "access-value",
            expiresIn: 3600,
            refreshToken: "refresh-value",
            tokenType: "Bearer",
            scope: "email"
        )

        try manager.save(response)

        XCTAssertEqual(try store.read(for: .gmail, kind: .accessToken), "access-value")
        XCTAssertEqual(try store.read(for: .gmail, kind: .refreshToken), "refresh-value")
        XCTAssertEqual(
            try store.read(for: .gmail, kind: .accessTokenExpiresAt),
            String(fixedNow.addingTimeInterval(3600).timeIntervalSince1970)
        )
        XCTAssertNil(try store.read(for: .iCloud, kind: .accessToken))
    }

    func testSaveWithoutNewRefreshTokenPreservesExistingRefreshToken() throws {
        let store = InMemoryCredentialStore()
        try store.save("existing-refresh", for: .gmail, kind: .refreshToken)
        let manager = GmailCredentialManager(store: store)
        let response = GmailOAuthTokenResponse(
            accessToken: "new-access",
            expiresIn: 1800,
            refreshToken: nil,
            tokenType: "Bearer",
            scope: nil
        )

        try manager.save(response)

        XCTAssertEqual(try store.read(for: .gmail, kind: .refreshToken), "existing-refresh")
    }

    func testDisconnectRemovesOnlySelectedAccountsCredentials() throws {
        let store = InMemoryCredentialStore()
        try store.save("gmail-access", for: .gmail, kind: .accessToken)
        try store.save("gmail-refresh", for: .gmail, kind: .refreshToken)
        try store.save("icloud-password", for: .iCloud, kind: .appPassword)

        try GmailCredentialManager(store: store).disconnect()

        XCTAssertNil(try store.read(for: .gmail, kind: .accessToken))
        XCTAssertNil(try store.read(for: .gmail, kind: .refreshToken))
        XCTAssertEqual(try store.read(for: .iCloud, kind: .appPassword), "icloud-password")
    }

    func testSaveRejectsNonGmailAccount() {
        let manager = GmailCredentialManager(store: InMemoryCredentialStore())
        let response = GmailOAuthTokenResponse(
            accessToken: "access",
            expiresIn: 100,
            refreshToken: nil,
            tokenType: "Bearer",
            scope: nil
        )

        XCTAssertThrowsError(try manager.save(response, for: .iCloud))
    }
}

private final class InMemoryCredentialStore: MailCredentialStoring {
    private var values: [String: String] = [:]

    func save(_ credential: String, for account: MailAccount, kind: MailCredentialKind) throws {
        values["\(account.rawValue).\(kind.rawValue)"] = credential
    }

    func read(for account: MailAccount, kind: MailCredentialKind) throws -> String? {
        values["\(account.rawValue).\(kind.rawValue)"]
    }

    func delete(for account: MailAccount, kind: MailCredentialKind) throws {
        values.removeValue(forKey: "\(account.rawValue).\(kind.rawValue)")
    }
}
