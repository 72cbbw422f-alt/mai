import Foundation

/// Decoded content of an RFC 2045/2046 message body.
public struct ICloudMIMEBody: Equatable {
    public struct Attachment: Equatable, Identifiable {
        public let id: String
        public let filename: String?
        public let contentType: String
        public let data: Data
        public var byteCount: Int { data.count }
    }

    public let plainText: String?
    public let html: String?
    public let attachments: [Attachment]

    public init(data: Data) throws {
        var collector = Collector()
        try Self.parseEntity(data, into: &collector, depth: 0)
        plainText = collector.plainText
        html = collector.html
        attachments = collector.attachments
    }

    private struct Collector {
        var plainText: String?
        var html: String?
        var attachments: [Attachment] = []
    }

    private struct EntityHeaders {
        let values: [String: String]

        var contentType: String { values["content-type"] ?? "text/plain" }
        var transferEncoding: String { values["content-transfer-encoding"]?.lowercased() ?? "7bit" }
        var disposition: String { values["content-disposition"] ?? "" }

        func parameter(_ name: String, in field: String) -> String? {
            guard let value = values[field] else { return nil }
            let pattern = "(?:^|;)\\\\s*" + NSRegularExpression.escapedPattern(for: name) + "=([^;]+)"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
                  let range = Range(match.range(at: 1), in: value) else { return nil }
            return String(value[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\\\""))
        }

        var mediaType: String {
            contentType.split(separator: ";", maxSplits: 1).first.map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            } ?? "text/plain"
        }
    }

    private static func parseEntity(_ data: Data, into collector: inout Collector, depth: Int) throws {
        guard depth <= 20 else { throw ICloudIMAPError.malformedResponse }
        let (headerData, bodyData) = splitHeaderAndBody(data)
        let headers = parseHeaders(headerData)
        let contentType = headers.mediaType

        if contentType == "multipart/alternative" || contentType.hasPrefix("multipart/"),
           let boundary = headers.parameter("boundary", in: "content-type") {
            for part in multipartParts(bodyData, boundary: boundary) {
                try parseEntity(part, into: &collector, depth: depth + 1)
            }
            return
        }

        let decoded = decodeTransferEncoding(bodyData, encoding: headers.transferEncoding)
        let disposition = headers.disposition.lowercased()
        let filename = headers.parameter("filename", in: "content-disposition")
            ?? headers.parameter("name", in: "content-type")
        let isAttachment = disposition.contains("attachment")
            || (filename != nil && contentType != "text/plain" && contentType != "text/html")

        if isAttachment {
            collector.attachments.append(.init(
                id: UUID().uuidString,
                filename: filename,
                contentType: contentType,
                data: decoded
            ))
            return
        }

        if contentType == "text/plain", collector.plainText == nil {
            collector.plainText = decodeText(decoded, headers: headers)
        } else if contentType == "text/html", collector.html == nil {
            collector.html = decodeText(decoded, headers: headers)
        } else if contentType == "message/rfc822" {
            try parseEntity(decoded, into: &collector, depth: depth + 1)
        }
    }

    private static func splitHeaderAndBody(_ data: Data) -> (Data, Data) {
        let crlfSeparator = Data([13, 10, 13, 10])
        let lfSeparator = Data([10, 10])
        if let range = data.range(of: crlfSeparator) {
            return (Data(data[..<range.lowerBound]), Data(data[range.upperBound...]))
        }
        if let range = data.range(of: lfSeparator) {
            return (Data(data[..<range.lowerBound]), Data(data[range.upperBound...]))
        }
        return (Data(), data)
    }

    private static func parseHeaders(_ data: Data) -> EntityHeaders {
        let raw = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let normalized = raw.replacingOccurrences(of: "\\r\\n", with: "\\n")
        var fields: [String: String] = [:]
        var current: String?
        for line in normalized.components(separatedBy: "\\n") {
            if line.hasPrefix(" ") || line.hasPrefix("\\t"), let current {
                fields[current, default: ""] += " " + line.trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let colon = line.firstIndex(of: ":") else { current = nil; continue }
            let name = String(line[..<colon]).lowercased().trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            fields[name] = value
            current = name
        }
        return EntityHeaders(values: fields)
    }

    private static func multipartParts(_ data: Data, boundary: String) -> [Data] {
        guard let raw = String(data: data, encoding: .isoLatin1) else { return [] }
        let marker = "--" + boundary
        let pieces = raw.components(separatedBy: marker)
        return pieces.dropFirst().compactMap { piece in
            if piece.hasPrefix("--") { return nil }
            var part = piece
            if part.hasPrefix("\\r\\n") { part.removeFirst(2) }
            else if part.hasPrefix("\\n") { part.removeFirst() }
            if let end = part.range(of: "\\r\\n--") { part = String(part[..<end.lowerBound]) }
            else if let end = part.range(of: "\\n--") { part = String(part[..<end.lowerBound]) }
            while part.hasSuffix("\\r\\n") { part.removeLast(2) }
            while part.hasSuffix("\\n") { part.removeLast() }
            return part.isEmpty ? nil : Data(part.utf8)
        }
    }

    private static func decodeTransferEncoding(_ data: Data, encoding: String) -> Data {
        switch encoding {
        case "base64":
            let compact = String(decoding: data, as: UTF8.self)
                .filter { !$0.isWhitespace }
            return Data(base64Encoded: compact) ?? data
        case "quoted-printable":
            return decodeQuotedPrintable(data)
        default:
            return data
        }
    }

    private static func decodeQuotedPrintable(_ data: Data) -> Data {
        let bytes = Array(data)
        var output = Data()
        var index = 0
        while index < bytes.count {
            if bytes[index] == 61 {
                if index + 2 < bytes.count, bytes[index + 1] == 13, bytes[index + 2] == 10 {
                    index += 3
                    continue
                }
                if index + 1 < bytes.count, bytes[index + 1] == 10 {
                    index += 2
                    continue
                }
                if index + 2 < bytes.count,
                   let high = hex(bytes[index + 1]), let low = hex(bytes[index + 2]) {
                    output.append(high * 16 + low)
                    index += 3
                    continue
                }
            }
            output.append(bytes[index])
            index += 1
        }
        return output
    }

    private static func hex(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 48...57: return byte - 48
        case 65...70: return byte - 55
        case 97...102: return byte - 87
        default: return nil
        }
    }

    private static func decodeText(_ data: Data, headers: EntityHeaders) -> String {
        let charset = headers.parameter("charset", in: "content-type")?.lowercased()
        let encoding: String.Encoding
        switch charset {
        case "iso-8859-1", "latin1", "windows-1252": encoding = .isoLatin1
        case "us-ascii", "ascii": encoding = .ascii
        default: encoding = .utf8
        }
        return String(data: data, encoding: encoding) ?? String(decoding: data, as: UTF8.self)
    }
}
