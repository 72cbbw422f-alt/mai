import XCTest
@testable import MailyUI

final class MailProviderConnectionServiceTests: XCTestCase {
    func testSuccessfulAuthorizationProducesConnectedAccountMetadata() async throws {
        let provider = StubMailProvider(
            account: .gmail,
            authorization: MailProviderAuthorization(emailAddress: "user@gmail.com")
        )

        let connection = try await MailProviderConnectionService().connect(
            account: .gmail,
            using: provider
        )

        XCTAssertEqual(connection.account, .gmail)
        XCTAssertEqual(connection.emailAddress, "user@gmail.com")
        XCTAssertEqual(connection.status, .connected)
        XCTAssertTrue(connection.hasValidReplyIdentity)
    }

    func testProviderForDifferentAccountIsRejected() async {
        let provider = StubMailProvider(
            account: .iCloud,
            authorization: MailProviderAuthorization(emailAddress: "user@icloud.com")
        )

        do {
            _ = try await MailProviderConnectionService().connect(account: .gmail, using: provider)
            XCTFail("Expected account mismatch to be rejected")
        } catch {
            XCTAssertEqual(error as? MailProviderError, .invalidAccount)
        }
    }

    func testProviderWithoutAuthorizationCapabilityIsRejected() async {
        let provider = StubMailProvider(
            account: .gmail,
            authorization: MailProviderAuthorization(emailAddress: "user@gmail.com"),
            capabilities: MailProviderCapabilities(
                supportsAuthorization: false,
                supportsFetching: false,
                supportsSending: false
            )
        )

        do {
            _ = try await MailProviderConnectionService().connect(account: .gmail, using: provider)
            XCTFail("Expected unsupported authorization to be rejected")
        } catch {
            XCTAssertEqual(error as? MailProviderError, .unsupportedOperation)
        }
    }

    func testInvalidProviderIdentityIsRejected() async {
        let provider = StubMailProvider(
            account: .gmail,
            authorization: MailProviderAuthorization(emailAddress: "not-an-email")
        )

        do {
            _ = try await MailProviderConnectionService().connect(account: .gmail, using: provider)
            XCTFail("Expected invalid email to be rejected")
        } catch {
            XCTAssertEqual(error as? MailProviderError, .invalidMessage)
        }
    }
}

private struct StubMailProvider: MailProvider {
    let account: MailAccount
    let authorization: MailProviderAuthorization
    var capabilities: MailProviderCapabilities

    init(
        account: MailAccount,
        authorization: MailProviderAuthorization,
        capabilities: MailProviderCapabilities = MailProviderCapabilities(
            supportsAuthorization: true,
            supportsFetching: true,
            supportsSending: true
        )
    ) {
        self.account = account
        self.authorization = authorization
        self.capabilities = capabilities
    }

    func authorize() async throws -> MailProviderAuthorization {
        authorization
    }

    func fetchMessages() async throws -> [MailMessage] {
        []
    }

    func send(_ message: MailOutgoingMessage) async throws {}
}
