import XCTest
@testable import MailyUI

final class GmailOAuthTransactionTests: XCTestCase {
    func testTransactionCreatesURLSafePKCEValues() {
        let transaction = GmailOAuthTransaction()

        XCTAssertFalse(transaction.state.isEmpty)
        XCTAssertFalse(transaction.codeVerifier.isEmpty)
        XCTAssertFalse(transaction.codeChallenge.isEmpty)
        XCTAssertFalse(transaction.state.contains("="))
        XCTAssertFalse(transaction.codeVerifier.contains("+"))
        XCTAssertFalse(transaction.codeChallenge.contains("/"))
    }

    func testCallbackReturnsCodeOnlyAfterRedirectAndStateValidation() throws {
        let transaction = GmailOAuthTransaction()
        let redirect = URL(string: "app.maily.ios:/oauth2redirect")!
        var components = URLComponents(url: redirect, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "state", value: transaction.state),
            URLQueryItem(name: "code", value: "authorization-code")
        ]

        let callback = try XCTUnwrap(components.url)
        XCTAssertEqual(
            try transaction.authorizationCode(from: callback, expectedRedirectURI: redirect),
            "authorization-code"
        )
    }

    func testCallbackRejectsStateMismatch() throws {
        let transaction = GmailOAuthTransaction()
        let redirect = URL(string: "app.maily.ios:/oauth2redirect")!
        var components = URLComponents(url: redirect, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "state", value: "wrong-state"),
            URLQueryItem(name: "code", value: "authorization-code")
        ]

        XCTAssertThrowsError(
            try transaction.authorizationCode(
                from: XCTUnwrap(components.url),
                expectedRedirectURI: redirect
            )
        )
    }

    func testCallbackRejectsRedirectMismatchAndAccessDenied() throws {
        let transaction = GmailOAuthTransaction()
        let redirect = URL(string: "app.maily.ios:/oauth2redirect")!
        XCTAssertThrowsError(
            try transaction.authorizationCode(
                from: URL(string: "app.maily.ios:/other?state=\(transaction.state)&code=abc")!,
                expectedRedirectURI: redirect
            )
        )

        XCTAssertThrowsError(
            try transaction.authorizationCode(
                from: URL(string: "app.maily.ios:/oauth2redirect?error=access_denied")!,
                expectedRedirectURI: redirect
            )
        )
    }
}

