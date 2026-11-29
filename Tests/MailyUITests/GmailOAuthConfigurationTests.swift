import XCTest
@testable import MailyUI

final class GmailOAuthConfigurationTests: XCTestCase {
    func testAuthorizationURLContainsPKCEAndExpectedScopes() throws {
        let redirect = URL(string: "app.maily.ios:/oauth2redirect")!
        let configuration = GmailOAuthConfiguration(
            clientID: "example-client.apps.googleusercontent.com",
            redirectURI: redirect
        )

        let url = try configuration.authorizationURL(
            state: "state-value",
            codeChallenge: "pkce-challenge"
        )
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        let values = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map {
            ($0.name, $0.value ?? "")
        })

        XCTAssertEqual(components.host, "accounts.google.com")
        XCTAssertEqual(values["client_id"], "example-client.apps.googleusercontent.com")
        XCTAssertEqual(values["redirect_uri"], redirect.absoluteString)
        XCTAssertEqual(values["response_type"], "code")
        XCTAssertEqual(values["state"], "state-value")
        XCTAssertEqual(values["code_challenge"], "pkce-challenge")
        XCTAssertEqual(values["code_challenge_method"], "S256")
        XCTAssertEqual(values["access_type"], "offline")
        XCTAssertTrue(values["scope"]?.contains("gmail.readonly") == true)
        XCTAssertFalse(values["scope"]?.contains("gmail.send") == true)
        XCTAssertFalse(values["scope"]?.contains("gmail.modify") == true)
    }

    func testAuthorizationURLRejectsMissingConfigurationOrPKCEValues() throws {
        let redirect = URL(string: "app.maily.ios:/oauth2redirect")!
        let missingClient = GmailOAuthConfiguration(clientID: "", redirectURI: redirect)
        XCTAssertFalse(missingClient.isConfigured)

        XCTAssertThrowsError(
            try missingClient.authorizationURL(state: "state", codeChallenge: "challenge")
        )

        let valid = GmailOAuthConfiguration(clientID: "client-id", redirectURI: redirect)
        XCTAssertThrowsError(
            try valid.authorizationURL(state: "", codeChallenge: "challenge")
        )
        XCTAssertThrowsError(
            try valid.authorizationURL(state: "state", codeChallenge: "")
        )
    }

    func testDuplicateScopesAreRemovedWithoutChangingOrder() {
        let redirect = URL(string: "app.maily.ios:/oauth2redirect")!
        let configuration = GmailOAuthConfiguration(
            clientID: "client-id",
            redirectURI: redirect,
            scopes: ["email", "openid", "email"]
        )

        XCTAssertEqual(configuration.scopes, ["email", "openid"])
    }
}
