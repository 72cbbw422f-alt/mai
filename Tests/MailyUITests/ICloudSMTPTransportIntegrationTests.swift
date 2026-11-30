import XCTest
@testable import MailyUI

/// Opt-in live test for Apple's SMTP endpoint. It performs EHLO and STARTTLS
/// only; it never authenticates or sends a message.
final class ICloudSMTPTransportIntegrationTests: XCTestCase {
    func testAppleSMTPAcceptsSTARTTLSAndCompletesEncryptedEHLO() async throws {
        guard ProcessInfo.processInfo.environment["MAILY_RUN_ICLOUD_SMTP_INTEGRATION"] == "1" else {
            throw XCTSkip("Set MAILY_RUN_ICLOUD_SMTP_INTEGRATION=1 to run the live Apple SMTP test.")
        }

        let transport = ICloudSMTPStreamTransport()
        do {
            try await transport.connect(
                host: ICloudMailConfiguration.smtpHost,
                port: ICloudMailConfiguration.smtpPort
            )
            let greeting = try ICloudSMTPProtocol.parseResponse(await transport.readLine())
            XCTAssertTrue(ICloudSMTPProtocol.accepts(greeting, expectedCode: 220))

            try await transport.send("EHLO maily.integration.test\r\n")
            let capabilities = try await readResponse(from: transport)
            XCTAssertEqual(capabilities.code, 250)
            XCTAssertTrue(capabilities.text.localizedCaseInsensitiveContains("STARTTLS"))

            try await transport.send("STARTTLS\r\n")
            let startTLSResponse = try ICloudSMTPProtocol.parseResponse(await transport.readLine())
            XCTAssertTrue(ICloudSMTPProtocol.accepts(startTLSResponse, expectedCode: 220))

            try await transport.startTLS()

            // The first write/read after STARTTLS forces the TLS handshake.
            // A successful EHLO response proves encrypted application traffic
            // works and the server certificate passed stream validation.
            try await transport.send("EHLO maily.integration.test\r\n")
            let encryptedCapabilities = try await readResponse(from: transport)
            XCTAssertEqual(encryptedCapabilities.code, 250)
        } catch {
            await transport.close()
            throw error
        }
        await transport.close()
    }

    private func readResponse(
        from transport: ICloudSMTPStreamTransport
    ) async throws -> ICloudSMTPProtocol.Response {
        var finalResponse: ICloudSMTPProtocol.Response?
        repeat {
            let response = try ICloudSMTPProtocol.parseResponse(await transport.readLine())
            guard response.code == 250 else {
                throw ICloudSMTPError.serverRejectedCommand
            }
            finalResponse = response
        } while finalResponse?.isFinalLine == false
        return try XCTUnwrap(finalResponse)
    }
}
