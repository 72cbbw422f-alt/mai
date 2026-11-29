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

    public func message(id: String) async throws -> GmailAPIMessage {
        guard !id.isEmpty else { throw MailProviderError.invalidMessage }
        return try await get(path: "messages/\(id)", query: [
            URLQueryItem(name: "format", value: "full")
        ])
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
            threadID: message.threadId,
            sender: sender.name.isEmpty ? (sender.email ?? "Unknown sender") : sender.name,
            senderEmail: sender.email,
            toRecipients: to,
            ccRecipients: cc,
            subject: (subject?.isEmpty == false ? subject : nil) ?? "(No subject)",
            preview: message.snippet ?? "",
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

    private static func initials(for name: String) -> String {
        let parts = name.split(whereSeparator: \.isWhitespace)
        let value = parts.prefix(2).compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "?" : value.uppercased()
    }

    private static func parseAddresses(_ value: String) -> [MailAddress] {
        value.split(separator: ",").map { parseAddress(String($0)) }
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
