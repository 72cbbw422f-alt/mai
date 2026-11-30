import Foundation

/// Deterministic SMTP wire-format helpers. The transport is responsible for
/// negotiating STARTTLS and must not send AUTH until TLS is established.
public enum ICloudSMTPProtocol {
    public enum Command: Equatable {
        case ehlo(hostname: String)
        case startTLS
        case authLogin
        case authUsername(String)
        case authPassword(String)
        case mailFrom(String)
        case recipient(String)
        case data
        case messageData(String)
        case quit
    }

    public struct Response: Equatable, Sendable {
        public let code: Int
        public let text: String
        public let isFinalLine: Bool

        public init(code: Int, text: String, isFinalLine: Bool) {
            self.code = code
            self.text = text
            self.isFinalLine = isFinalLine
        }
    }

    public static func encode(_ command: Command) throws -> String {
        switch command {
        case let .ehlo(hostname):
            guard isSafeAtom(hostname) else { throw ICloudSMTPError.invalidCommand }
            return "EHLO \(hostname)\r\n"
        case .startTLS:
            return "STARTTLS\r\n"
        case .authLogin:
            return "AUTH LOGIN\r\n"
        case let .authUsername(username):
            guard !username.isEmpty, !containsLineBreak(username) else { throw ICloudSMTPError.invalidCommand }
            return Data(username.utf8).base64EncodedString() + "\r\n"
        case let .authPassword(password):
            guard !password.isEmpty, !containsLineBreak(password) else { throw ICloudSMTPError.invalidCommand }
            return Data(password.utf8).base64EncodedString() + "\r\n"
        case let .mailFrom(address):
            guard MailAddress.isValidEmailAddress(address), !containsLineBreak(address) else {
                throw ICloudSMTPError.invalidAddress
            }
            return "MAIL FROM:<\(address)>\r\n"
        case let .recipient(address):
            guard MailAddress.isValidEmailAddress(address), !containsLineBreak(address) else {
                throw ICloudSMTPError.invalidAddress
            }
            return "RCPT TO:<\(address)>\r\n"
        case .data:
            return "DATA\r\n"
        case let .messageData(message):
            guard !message.isEmpty, !message.contains("\0") else { throw ICloudSMTPError.invalidMessage }
            let normalized = message
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
            let stuffed = normalized
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.hasPrefix(".") ? "." + line : String(line) }
                .joined(separator: "\r\n")
            return stuffed + "\r\n.\r\n"
        case .quit:
            return "QUIT\r\n"
        }
    }

    /// Parses one SMTP response line. A hyphen after the code means the
    /// response is multiline; a space marks the final line.
    public static func parseResponse(_ line: String) throws -> Response {
        let bytes = Array(line.utf8)
        guard bytes.count >= 4,
              bytes.prefix(3).allSatisfy({ (48...57).contains($0) }),
              bytes[3] == 32 || bytes[3] == 45,
              let code = Int(String(decoding: bytes.prefix(3), as: UTF8.self)) else {
            throw ICloudSMTPError.malformedResponse
        }
        let text = String(decoding: bytes.dropFirst(4), as: UTF8.self)
        return Response(code: code, text: text, isFinalLine: bytes[3] == 32)
    }

    /// Returns true only when the final line of a complete response has the
    /// expected status code. Callers must collect every line in a multiline response.
    public static func accepts(_ response: Response, expectedCode: Int) -> Bool {
        response.isFinalLine && response.code == expectedCode
    }

    private static func isSafeAtom(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.allSatisfy {
            ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90) ||
            ($0 >= 97 && $0 <= 122) || $0 == 45 || $0 == 46
        }
    }

    private static func containsLineBreak(_ value: String) -> Bool {
        value.unicodeScalars.contains { $0.value == 10 || $0.value == 13 }
    }
}

public enum ICloudSMTPError: Error, Equatable {
    case invalidCommand
    case invalidAddress
    case invalidMessage
    case authenticationRejected
    case serverRejectedCommand
    case connectionFailed
    case tlsNegotiationFailed
    case malformedResponse
}
