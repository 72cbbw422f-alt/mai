import Foundation

/// Builds a minimal UTF-8 text/plain RFC 5322 message for Gmail's raw send endpoint.
public enum GmailMIMEBuilder {
    public static func rawMessage(from message: MailOutgoingMessage) throws -> String {
        guard message.account == .gmail,
              !message.to.isEmpty,
              (message.to + message.cc).allSatisfy({ address in
                  guard let email = address.email,
                        MailAddress.isValidEmailAddress(email),
                        !email.contains(where: \.isNewline),
                        !address.name.contains(where: \.isNewline) else { return false }
                  return true
              }),
              !message.subject.contains(where: \.isNewline) else {
            throw MailProviderError.invalidMessage
        }

        let toHeader = message.to.map(formatAddress).joined(separator: ", ")
        let ccHeader = message.cc.isEmpty ? nil : message.cc.map(formatAddress).joined(separator: ", ")
        let subjectHeader = encodedHeader(message.subject)
        let replyReference = message.inReplyToMessageID?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let replyReference, (replyReference.contains(where: \.isNewline) || !replyReference.hasPrefix("<") || !replyReference.hasSuffix(">")) {
            throw MailProviderError.invalidMessage
        }
        let bodyData = Data(message.body.utf8)
        let encodedBody = bodyData.base64EncodedString(options: [])
        let wrappedBody = encodedBody.chunked(into: 76).joined(separator: "\r\n")

        var headers = [
            "To: \(toHeader)",
            "Subject: \(subjectHeader)",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: base64"
        ]
        if let ccHeader { headers.insert("Cc: \(ccHeader)", at: 1) }
        if let replyReference {
            headers.append("In-Reply-To: \\(replyReference)")
            headers.append("References: \\(replyReference)")
        }
        let mime = headers.joined(separator: "\r\n") + "\r\n\r\n" + wrappedBody
        return Data(mime.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formatAddress(_ address: MailAddress) -> String {
        guard let email = address.email else { return "" }
        guard !address.name.isEmpty else { return email }
        return "\(encodedHeader(address.name)) <\(email)>"
    }

    private static func encodedHeader(_ value: String) -> String {
        guard value.unicodeScalars.contains(where: { $0.value > 127 }) else {
            return value
        }
        return "=?UTF-8?B?\(Data(value.utf8).base64EncodedString())?="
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
