import Foundation

/// SMTP transport contract. Implementations must connect without sending
/// credentials, then upgrade the same socket to validated TLS in startTLS().
public protocol ICloudSMTPLineTransport: Sendable {
    func connect(host: String, port: Int) async throws
    func startTLS() async throws
    func send(_ data: String) async throws
    func readLine() async throws -> String
    func close() async
}

/// iCloud SMTP submission client. AUTH is deliberately unavailable until the
/// transport confirms STARTTLS has completed successfully.
public struct ICloudSMTPClient: Sendable {
    private let transport: any ICloudSMTPLineTransport
    private let hostname: String

    public init(
        transport: any ICloudSMTPLineTransport,
        hostname: String = "maily.local"
    ) {
        self.transport = transport
        self.hostname = hostname
    }

    public func send(
        configuration: ICloudMailConfiguration,
        appPassword: String,
        message: MailOutgoingMessage
    ) async throws {
        guard !appPassword.isEmpty,
              message.account == .iCloud,
              message.hasRecipients,
              (message.to + message.cc).allSatisfy({ address in
                  guard let email = address.email else { return false }
                  return MailAddress.isValidEmailAddress(email)
                      && !email.contains(where: \.isNewline)
                      && !address.name.contains(where: \.isNewline)
              }),
              !message.subject.contains(where: \.isNewline),
              Self.isSafeMessageID(message.inReplyToMessageID) else {
            throw ICloudSMTPError.invalidMessage
        }

        do {
            try await transport.connect(
                host: ICloudMailConfiguration.smtpHost,
                port: ICloudMailConfiguration.smtpPort
            )
            try await expectGreeting(220)
            try await command(.ehlo(hostname: hostname), accepted: [250])
            try await command(.startTLS, accepted: [220])
            try await transport.startTLS()
            // RFC 3207 requires a fresh EHLO after TLS negotiation.
            try await command(.ehlo(hostname: hostname), accepted: [250])
            try await command(.authLogin, accepted: [334])
            try await command(.authUsername(configuration.username), accepted: [334])
            try await command(.authPassword(appPassword), accepted: [235])
            try await command(.mailFrom(configuration.emailAddress), accepted: [250])

            for recipient in message.to + message.cc {
                guard let email = recipient.email else { throw ICloudSMTPError.invalidAddress }
                try await command(.recipient(email), accepted: [250, 251])
            }

            try await command(.data, accepted: [354])
            let mime = try Self.makeMIMEMessage(message, from: configuration.emailAddress)
            try await transport.send(ICloudSMTPProtocol.encode(.messageData(mime)))
            try await expectResponse([250])
            try await command(.quit, accepted: [221])
            await transport.close()
        } catch {
            await transport.close()
            throw error
        }
    }

    private func expectGreeting(_ expected: Int) async throws {
        let response = try await readResponse()
        guard response.code == expected else {
            throw ICloudSMTPError.serverRejectedCommand
        }
    }

    private func command(
        _ command: ICloudSMTPProtocol.Command,
        accepted codes: Set<Int>
    ) async throws {
        try await transport.send(ICloudSMTPProtocol.encode(command))
        try await expectResponse(codes)
    }

    private func expectResponse(_ codes: Set<Int>) async throws {
        let response = try await readResponse()
        guard codes.contains(response.code) else {
            if response.code == 535 || response.code == 534 {
                throw ICloudSMTPError.authenticationRejected
            }
            throw ICloudSMTPError.serverRejectedCommand
        }
    }

    private func readResponse() async throws -> ICloudSMTPProtocol.Response {
        var first: ICloudSMTPProtocol.Response?
        while true {
            let line = try await transport.readLine()
            let response = try ICloudSMTPProtocol.parseResponse(line)
            if let first, first.code != response.code {
                throw ICloudSMTPError.malformedResponse
            }
            if first == nil { first = response }
            if response.isFinalLine { return response }
        }
    }

    private static func isSafeMessageID(_ value: String?) -> Bool {
        guard let value else { return true }
        guard value.first == "<", value.last == ">",
              !value.contains(where: \.isWhitespace),
              !value.contains(where: \.isNewline) else { return false }
        let identifier = value.dropFirst().dropLast()
        return identifier.contains("@") && !identifier.contains("<") && !identifier.contains(">")
    }

    private static func makeMIMEMessage(_ message: MailOutgoingMessage, from sender: String) throws -> String {
        guard !message.subject.contains(where: \.isNewline),
              isSafeMessageID(message.inReplyToMessageID),
              (message.to + message.cc).allSatisfy({ address in
                  guard let email = address.email else { return false }
                  return MailAddress.isValidEmailAddress(email)
                      && !email.contains(where: \.isNewline)
                      && !address.name.contains(where: \.isNewline)
              }) else {
            throw ICloudSMTPError.invalidMessage
        }

        func headerValue(_ value: String) -> String {
            guard value.unicodeScalars.contains(where: { $0.value > 127 }) else { return value }
            return "=?UTF-8?B?\(Data(value.utf8).base64EncodedString())?="
        }
        func format(_ address: MailAddress) -> String {
            guard let email = address.email else { return "" }
            return address.name.isEmpty ? email : "\(headerValue(address.name)) <\(email)>"
        }

        guard MailAddress.isValidEmailAddress(sender), !sender.contains(where: \.isNewline) else { throw ICloudSMTPError.invalidAddress }

        var headers = [
            "From: \(sender)",
            "Subject: \(headerValue(message.subject))",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: base64"
        ]
        if !message.to.isEmpty {
            headers.insert("To: \(message.to.map(format).joined(separator: ", "))", at: 0)
        }
        if !message.cc.isEmpty {
            headers.insert("Cc: \(message.cc.map(format).joined(separator: ", "))", at: message.to.isEmpty ? 0 : 1)
        }
        if let messageID = message.inReplyToMessageID {
            headers.append("In-Reply-To: \(messageID)")
            headers.append("References: \(messageID)")
        }
        let encodedBody = Data(message.body.utf8).base64EncodedString()
        let wrappedBody = encodedBody
            .chunked(into: 76)
            .joined(separator: "\r\n")
        return headers.joined(separator: "\r\n") + "\r\n\r\n" + wrappedBody
    }
}

private extension String {
    func chunked(into size: Int) -> [String] {
        guard size > 0 else { return [self] }
        var result: [String] = []
        var start = startIndex
        while start < endIndex {
            let end = index(start, offsetBy: size, limitedBy: endIndex) ?? endIndex
            result.append(String(self[start..<end]))
            start = end
        }
        return result
    }
}
