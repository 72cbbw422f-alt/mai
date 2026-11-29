import XCTest
@testable import MailyUI

final class ICloudMailConfigurationTests: XCTestCase {
    func testUsesAppleMailEndpointsAndSecurePorts() {
        XCTAssertEqual(ICloudMailConfiguration.imapHost, "imap.mail.me.com")
        XCTAssertEqual(ICloudMailConfiguration.imapPort, 993)
        XCTAssertEqual(ICloudMailConfiguration.smtpHost, "smtp.mail.me.com")
        XCTAssertEqual(ICloudMailConfiguration.smtpPort, 587)
        XCTAssertEqual(ICloudMailConfiguration.credentialKind, .appPassword)
    }

    func testNormalizesSupportedICloudAddresses() throws {
        let config = try ICloudMailConfiguration(emailAddress: "  User@iCloud.com ")
        XCTAssertEqual(config.emailAddress, "user@icloud.com")
        XCTAssertEqual(config.username, "user@icloud.com")
    }

    func testAcceptsLegacyMeAndMacAddresses() throws {
        XCTAssertNoThrow(try ICloudMailConfiguration(emailAddress: "user@me.com"))
        XCTAssertNoThrow(try ICloudMailConfiguration(emailAddress: "user@mac.com"))
    }

    func testRejectsInvalidOrNonICloudAddresses() {
        XCTAssertThrowsError(try ICloudMailConfiguration(emailAddress: ""))
        XCTAssertThrowsError(try ICloudMailConfiguration(emailAddress: "user@gmail.com"))
        XCTAssertThrowsError(try ICloudMailConfiguration(emailAddress: "not-an-email"))
    }
}
