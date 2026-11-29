import Foundation

public struct GmailMessagePage: Decodable, Equatable {
    public struct MessageReference: Decodable, Equatable {
        public let id: String
        public let threadId: String?
    }

    public let messages: [MessageReference]?
    public let nextPageToken: String?
    public let resultSizeEstimate: Int?
}

public struct GmailAPIMessage: Decodable, Equatable {
    public struct Payload: Decodable, Equatable {
        public struct Header: Decodable, Equatable {
            public let name: String
            public let value: String
        }

        public let headers: [Header]?
        public let mimeType: String?
        public let body: Body?
        public let parts: [Payload]?
    }

    public struct Body: Decodable, Equatable {
        public let data: String?
        public let size: Int?
    }

    public let id: String
    public let threadId: String?
    public let snippet: String?
    public let internalDate: String?
    public let labelIds: [String]?
    public let payload: Payload?
}

public struct GmailProfile: Decodable, Equatable {
    public let emailAddress: String
    public let messagesTotal: Int?
    public let threadsTotal: Int?
    public let historyId: String?
}

public struct GmailHistoryPage: Decodable, Equatable {
    public struct MessageReference: Decodable, Equatable {
        public let id: String
        public let threadId: String?
        public let labelIds: [String]?
    }

    public struct Record: Decodable, Equatable {
        public struct Added: Decodable, Equatable {
            public let message: MessageReference
        }
        public struct LabelsChanged: Decodable, Equatable {
            public let message: MessageReference
        }
        public let messages: [MessageReference]?
        public let messagesAdded: [Added]?
        public let labelsAdded: [LabelsChanged]?
        public let labelsRemoved: [LabelsChanged]?
        public let messagesDeleted: [Added]?
    }

    public let history: [Record]?
    public let historyId: String?
    public let nextPageToken: String?
}

/// Thin Gmail REST client. Authentication is injected as a token closure so secrets
/// never enter message models or logs.
public struct GmailAPIClient {
    private let session: URLSession
    private let accessToken: () async throws -> String
    private let baseURL = URL(string: "https://gmail.googleapis.com/gmail/v1/users/me")!

    public init(
        session: URLSession = .shared,
        accessToken: @escaping () async throws -> String
    ) {
        self.session = session
        self.accessToken = accessToken
    }

    public func profile() async throws -> GmailProfile {
        try await get(path: "profile", query: [])
    }

    public func listMessages(maxResults: Int = 50, pageToken: String? = nil) async throws -> GmailMessagePage {
        var query = [
            URLQueryItem(name: "maxResults", value: String(min(max(maxResults, 1), 100))),
            URLQueryItem(name: "labelIds", value: "INBOX")
        ]
        if let pageToken, !pageToken.isEmpty {
            query.append(URLQueryItem(name: "pageToken", value: pageToken))
        }
        return try await get(path: "messages", query: query)
    }

    public func history(startHistoryID: String, pageToken: String? = nil) async throws -> GmailHistoryPage {
        var query = [
            URLQueryItem(name: "startHistoryId", value: startHistoryID),
            URLQueryItem(name: "historyTypes", value: "messageAdded"),
            URLQueryItem(name: "historyTypes", value: "labelAdded"),
            URLQueryItem(name: "historyTypes", value: "labelRemoved"),
            URLQueryItem(name: "historyTypes", value: "messageDeleted"),
            URLQueryItem(name: "maxResults", value: "100")
        ]
        if let pageToken, !pageToken.isEmpty { query.append(URLQueryItem(name: "pageToken", value: pageToken)) }
        return try await get(path: "history", query: query)
    }

    public func message(id: String) async throws -> GmailAPIMessage {
        guard !id.isEmpty else { throw MailProviderError.invalidMessage }
        return try await get(path: "messages/\(id)", query: [
            URLQueryItem(name: "format", value: "full")
        ])
    }

    public func modifyMessage(id: String, addLabelIDs: [String] = [], removeLabelIDs: [String] = []) async throws {
        guard !id.isEmpty else { throw MailProviderError.invalidMessage }
        try await post(path: "messages/\(id)/modify", body: ["addLabelIds": addLabelIDs, "removeLabelIds": removeLabelIDs])
    }

    public func trashMessage(id: String) async throws {
        guard !id.isEmpty else { throw MailProviderError.invalidMessage }
        try await post(path: "messages/\(id)/trash", body: [:])
    }

    public func sendMessage(raw: String, threadID: String? = nil) async throws {
        guard !raw.isEmpty else { throw MailProviderError.invalidMessage }
        var body: [String: String] = ["raw": raw]
        if let threadID, !threadID.isEmpty { body["threadId"] = threadID }
        let token = try await accessToken()
        let url = baseURL.appendingPathComponent("messages/send")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \\(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MailProviderError.temporaryFailure }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { throw MailProviderError.authorizationRequired }
            throw GmailAPIError.httpStatus(http.statusCode)
        }
    }

    private func post(path: String, body: [String: [String]]) async throws {
        let token = try await accessToken()
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MailProviderError.temporaryFailure }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { throw MailProviderError.authorizationRequired }
            throw GmailAPIError.httpStatus(http.statusCode)
        }
    }

    private func get<T: Decodable>(path: String, query: [URLQueryItem]) async throws -> T {
        let token = try await accessToken()
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        ) else {
            throw MailProviderError.temporaryFailure
        }
        components.queryItems = query.isEmpty ? nil : query

        guard let url = components.url else { throw MailProviderError.temporaryFailure }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw MailProviderError.temporaryFailure
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { throw MailProviderError.authorizationRequired }
            throw GmailAPIError.httpStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw GmailAPIError.invalidResponse
        }
    }
}

public enum GmailAPIError: Error, Equatable {
    case httpStatus(Int)
    case invalidResponse
}

/// Maps Gmail's provider payload into Maily's provider-neutral inbox model.
public enum GmailMessageMapper {
    public static func map(_ message: GmailAPIMessage, account: MailAccount = .gmail) -> MailMessage {
        let headers = message.payload?.headers ?? []
        func header(_ name: String) -> String? {
            headers.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
        }

        let sender = parseAddress(header("From") ?? "")
        let to = parseAddresses(header("To") ?? "")
        let cc = parseAddresses(header("Cc") ?? "")
        let date = message.internalDate.flatMap { milliseconds -> Date? in
            guard let value = Double(milliseconds) else { return nil }
            return Date(timeIntervalSince1970: value / 1000)
        }
        let labels = Set(message.labelIds ?? [])
        let subject = header("Subject")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayDate = date.map {
            $0.formatted(date: .omitted, time: .shortened)
        } ?? ""

        return MailMessage(
            providerMessageID: message.id,
            rfcMessageID: header("Message-ID"),
            threadID: message.threadId,
            sender: sender.name.isEmpty ? (sender.email ?? "Unknown sender") : sender.name,
            senderEmail: sender.email,
            toRecipients: to,
            ccRecipients: cc,
            subject: (subject?.isEmpty == false ? subject : nil) ?? "(No subject)",
            preview: message.snippet ?? "",
            bodyText: decodedBody(from: message.payload),
            timeLabel: displayDate,
            sentAt: date,
            account: account,
            initials: initials(for: sender.name.isEmpty ? sender.email ?? "?" : sender.name),
            isUnread: labels.contains("UNREAD"),
            isImportant: labels.contains("IMPORTANT"),
            isFlagged: labels.contains("STARRED"),
            category: labels.contains("CATEGORY_PROMOTIONS") ? "Promotions"
                : labels.contains("CATEGORY_SOCIAL") ? "Social"
                : labels.contains("CATEGORY_UPDATES") ? "Updates"
                : labels.contains("CATEGORY_FORUMS") ? "Forums" : "Inbox"
        )
    }

    /// Prefers text/plain parts and falls back to a lightly stripped text/html part.
    private static func decodedBody(from payload: GmailAPIMessage.Payload?) -> String? {
        guard let payload else { return nil }
        let plainParts = collectBodyParts(payload, mimeType: "text/plain")
        let htmlParts = plainParts.isEmpty ? collectBodyParts(payload, mimeType: "text/html") : []
        let selected = plainParts.isEmpty ? htmlParts : plainParts
        let text = selected.joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return plainParts.isEmpty ? stripHTML(text) : text
    }

    private static func collectBodyParts(_ payload: GmailAPIMessage.Payload, mimeType: String) -> [String] {
        var values: [String] = []
        if payload.mimeType?.caseInsensitiveCompare(mimeType) == .orderedSame,
           let encoded = payload.body?.data,
           let decoded = decodeBase64URL(encoded), !decoded.isEmpty {
            values.append(decoded)
        }
        for part in payload.parts ?? [] {
            values.append(contentsOf: collectBodyParts(part, mimeType: mimeType))
        }
        return values
    }

    private static func decodeBase64URL(_ value: String) -> String? {
        var base64 = value.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder != 0 { base64 += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: base64) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func stripHTML(_ value: String) -> String {
        var text = value
        let discardedContentPatterns = [
            #"(?is)<(script|style)[^>]*>.*?</\1>"#,
            #"(?is)<(head|title)[^>]*>.*?</\1>"#
        ]
        for pattern in discardedContentPatterns {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }

        text = text.replacingOccurrences(
            of: #"(?i)<\s*(br|hr)\s*/?\s*>|</\s*(p|div|li|tr|h[1-6]|blockquote)\s*>"#,
            with: "\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)

        let entities = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&mdash;": "—", "&ndash;": "–", "&hellip;": "…",
            "&copy;": "©", "&reg;": "®"
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement, options: .caseInsensitive)
        }

        if let regex = try? NSRegularExpression(pattern: #"&#(x[0-9a-fA-F]+|[0-9]+);"#) {
            let source = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: source.length))
            for match in matches.reversed() where match.numberOfRanges > 1 {
                let token = source.substring(with: match.range(at: 1))
                let value: UInt32?
                if token.lowercased().hasPrefix("x") {
                    value = UInt32(token.dropFirst(), radix: 16)
                } else {
                    value = UInt32(token)
                }
                guard let value, let scalar = UnicodeScalar(value) else { continue }
                text = (text as NSString).replacingCharacters(in: match.range, with: String(Character(scalar)))
            }
        }

        let lines = text.components(separatedBy: .newlines).map {
            $0.replacingOccurrences(of: #"[\t ]+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func initials(for name: String) -> String {
        let parts = name.split(whereSeparator: \.isWhitespace)
        let value = parts.prefix(2).compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "?" : value.uppercased()
    }

    private static func parseAddresses(_ value: String) -> [MailAddress] {
        var components: [String] = []
        var current = ""
        var isInsideQuotes = false
        var isEscaped = false
        var angleBracketDepth = 0

        for character in value {
            if isEscaped {
                current.append(character)
                isEscaped = false
                continue
            }
            if character == "\\" && isInsideQuotes {
                current.append(character)
                isEscaped = true
                continue
            }
            if character == "\"" {
                isInsideQuotes.toggle()
                current.append(character)
                continue
            }
            if !isInsideQuotes {
                if character == "<" { angleBracketDepth += 1 }
                if character == ">" { angleBracketDepth = max(0, angleBracketDepth - 1) }
                if character == "," && angleBracketDepth == 0 {
                    let component = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !component.isEmpty { components.append(component) }
                    current = ""
                    continue
                }
            }
            current.append(character)
        }

        let finalComponent = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !finalComponent.isEmpty { components.append(finalComponent) }
        return components.map(parseAddress)
    }

    private static func parseAddress(_ value: String) -> MailAddress {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let open = trimmed.lastIndex(of: "<"),
              let close = trimmed.lastIndex(of: ">"),
              open < close else {
            return MailAddress(name: trimmed, email: MailAddress.isValidEmailAddress(trimmed) ? trimmed : nil)
        }
        let name = String(trimmed[..<open]).trimmingCharacters(in: CharacterSet(charactersIn: " \""))
        let email = String(trimmed[trimmed.index(after: open)..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
        return MailAddress(name: name, email: MailAddress.isValidEmailAddress(email) ? email : nil)
    }
}
