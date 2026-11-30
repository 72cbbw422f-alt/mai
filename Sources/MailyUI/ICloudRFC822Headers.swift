import Foundation

/// Parsed, provider-neutral fields from an RFC 5322 header block.
/// MIME body decoding is intentionally handled separately.
public struct ICloudRFC822Headers: Equatable {
    public let subject: String
    public let from: MailAddress?
    public let to: [MailAddress]
    public let cc: [MailAddress]
    public let messageID: String?
    public let date: Date?

    public init(data: Data) throws {
        guard let raw = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1) else {
            throw ICloudIMAPError.malformedResponse
        }
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        var fields: [(String, String)] = []
        for line in normalized.components(separatedBy: "\n") {
            if line.isEmpty { break }
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), let last = fields.popLast() {
                fields.append((last.0, last.1 + " " + line.trimmingCharacters(in: .whitespaces)))
                continue
            }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            fields.append((name, value))
        }

        func values(_ name: String) -> [String] {
            fields.filter { $0.0 == name }.map(\.1)
        }
        subject = Self.decodeHeaderWords(values("subject").last ?? "")
        from = Self.parseAddresses(values("from").last ?? "").first
        to = Self.parseAddresses(values("to").joined(separator: ","))
        cc = Self.parseAddresses(values("cc").joined(separator: ","))
        messageID = values("message-id").last?.trimmingCharacters(in: .whitespacesAndNewlines)
        date = Self.parseDate(values("date").last)
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        if let date = formatter.date(from: value) { return date }
        formatter.dateFormat = "d MMM yyyy HH:mm:ss Z"
        return formatter.date(from: value)
    }

    private static func parseAddresses(_ value: String) -> [MailAddress] {
        value.split(separator: ",").compactMap { component in
            let item = component.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { return nil }
            if let left = item.lastIndex(of: "<"), let right = item[item.index(after: left)...].firstIndex(of: ">"), left < right {
                let name = String(item[..<left]).trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                let email = String(item[item.index(after: left)..<right]).trimmingCharacters(in: .whitespaces)
                return MailAddress(name: decodeHeaderWords(name), email: email.isEmpty ? nil : email)
            }
            let bare = item.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
            return MailAddress(name: bare, email: bare.contains("@") ? bare : nil)
        }
    }

    private static func decodeHeaderWords(_ value: String) -> String {
        // Decode common RFC 2047 encoded words without changing ordinary UTF-8 headers.
        let pattern = #"=\?([^?]+)\?([bBqQ])\?([^?]*)\?="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return value }
        let nsValue = value as NSString
        let matches = regex.matches(in: value, range: NSRange(location: 0, length: nsValue.length))
        guard !matches.isEmpty else { return value }
        var result = value
        for match in matches.reversed() {
            guard match.numberOfRanges == 4 else { continue }
            let charset = nsValue.substring(with: match.range(at: 1)).lowercased()
            let encoding = nsValue.substring(with: match.range(at: 2)).lowercased()
            let payload = nsValue.substring(with: match.range(at: 3))
            let bytes: Data?
            if encoding == "b" {
                bytes = Data(base64Encoded: payload)
            } else {
                let decoded = payload.replacingOccurrences(of: "_", with: " ")
                var output = Data()
                let characters = Array(decoded.utf8)
                var index = 0
                while index < characters.count {
                    if characters[index] == 61, index + 2 < characters.count,
                       let byte = UInt8(String(decoding: characters[(index + 1)...(index + 2)], as: UTF8.self), radix: 16) {
                        output.append(byte)
                        index += 3
                    } else {
                        output.append(characters[index])
                        index += 1
                    }
                }
                bytes = output
            }
            guard let bytes else { continue }
            let decoded = String(data: bytes, encoding: charset == "iso-8859-1" || charset == "windows-1252" ? .isoLatin1 : .utf8) ?? String(decoding: bytes, as: UTF8.self)
            if let range = Range(match.range, in: result) {
                result.replaceSubrange(range, with: decoded)
            }
        }
        return result
    }
}
