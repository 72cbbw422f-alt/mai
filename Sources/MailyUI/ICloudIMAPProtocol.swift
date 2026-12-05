import Foundation

/// Small, testable IMAP wire-format helpers. Network transport and mailbox
/// state are intentionally separate so protocol framing can be verified first.
public enum ICloudIMAPProtocol {
    public enum Command: Equatable {
        case capability
        case login(username: String, password: String)
        case selectInbox
        case uidSearchAll
        case uidSearchFrom(uid: String)
        case uidFetchFlagsAll
        case uidFetchFlags(uids: [String])
        case uidStoreFlag(uid: String, flag: ICloudStoreFlag, enabled: Bool)
        case uidMove(uid: String, destination: ICloudMailboxDestination)
        case uidFetchEnvelopeAndBody(uid: String)
        case logout
    }

    public static func encode(_ command: Command, tag: String) throws -> String {
        guard isValidTag(tag) else { throw ICloudIMAPError.invalidCommand }
        let line: String
        switch command {
        case .capability:
            line = "CAPABILITY"
        case let .login(username, password):
            guard !username.isEmpty, !password.isEmpty,
                  !containsLineBreak(username), !containsLineBreak(password) else {
                throw ICloudIMAPError.invalidCommand
            }
            line = "LOGIN \(quote(username)) \(quote(password))"
        case .selectInbox:
            line = "SELECT INBOX"
        case .uidSearchAll:
            line = "UID SEARCH ALL"
        case let .uidSearchFrom(uid):
            guard !uid.isEmpty, uid.unicodeScalars.allSatisfy({ (48...57).contains(Int($0.value)) }) else {
                throw ICloudIMAPError.invalidCommand
            }
            line = "UID SEARCH UID " + uid + ":*"
        case .uidFetchFlagsAll:
            line = "UID FETCH 1:* (UID FLAGS)"
        case let .uidFetchFlags(uids):
            guard !uids.isEmpty, uids.allSatisfy({ !$0.isEmpty && $0.unicodeScalars.allSatisfy { (48...57).contains(Int($0.value)) } }) else {
                throw ICloudIMAPError.invalidCommand
            }
            line = "UID FETCH " + uids.joined(separator: ",") + " (UID FLAGS)"
        case let .uidStoreFlag(uid, flag, enabled):
            guard !uid.isEmpty, uid.unicodeScalars.allSatisfy({ (48...57).contains(Int($0.value)) }) else { throw ICloudIMAPError.invalidCommand }
            let operation = enabled ? "+FLAGS.SILENT" : "-FLAGS.SILENT"
            line = "UID STORE " + uid + " " + operation + " (\\" + flag.rawValue + ")"
        case let .uidMove(uid, destination):
            guard !uid.isEmpty, uid.unicodeScalars.allSatisfy({ (48...57).contains(Int($0.value)) }) else { throw ICloudIMAPError.invalidCommand }
            line = "UID MOVE " + uid + " \"" + destination.rawValue + "\""
        case let .uidFetchEnvelopeAndBody(uid):
            guard !uid.isEmpty, uid.unicodeScalars.allSatisfy({ (48...57).contains(Int($0.value)) }) else {
                throw ICloudIMAPError.invalidCommand
            }
            line = "UID FETCH \(uid) (UID ENVELOPE BODY.PEEK[HEADER] BODY.PEEK[TEXT])"
        case .logout:
            line = "LOGOUT"
        }
        return "\(tag) \(line)\r\n"
    }

    /// Extracts the UID numbers from an untagged SEARCH response.
    /// A response with no matches is represented by an empty array.
    public static func searchResults(in line: String) -> [String]? {
        let fields = line.split(whereSeparator: \.isWhitespace)
        guard fields.count >= 2, fields[0] == "*", fields[1].uppercased() == "SEARCH" else {
            return nil
        }
        let values = fields.dropFirst(2)
        guard values.allSatisfy({ value in
            !value.isEmpty && value.unicodeScalars.allSatisfy { (48...57).contains(Int($0.value)) }
        }) else { return nil }
        return values.map(String.init)
    }

    /// Parses one untagged FETCH response containing UID and FLAGS.
    public static func flagResult(in line: String) -> ICloudMessageFlags? {
        let pattern = #"^\*\s+\d+\s+FETCH\s+\(.*?UID\s+(\d+).*?FLAGS\s+\(([^)]*)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let uidRange = Range(match.range(at: 1), in: line),
              let flagsRange = Range(match.range(at: 2), in: line) else { return nil }
        let flags = Set(line[flagsRange].split(whereSeparator: \.isWhitespace).map { $0.lowercased() })
        return ICloudMessageFlags(uid: String(line[uidRange]), isUnread: !flags.contains(#"\seen"#), isFlagged: flags.contains(#"\flagged"#))
    }

    /// Returns the octet count when a server response line ends with an IMAP literal marker.
    /// Literal payloads are byte-counted and may themselves contain CR/LF.
    public static func literalByteCount(in line: String) -> Int? {
        guard let open = line.lastIndex(of: "{"), line.hasSuffix("}") else { return nil }
        let digits = line[line.index(after: open)..<line.index(before: line.endIndex)]
        guard !digits.isEmpty, digits.unicodeScalars.allSatisfy({ (48...57).contains(Int($0.value)) }),
              let count = Int(digits), count <= 25 * 1024 * 1024 else { return nil }
        return count
    }

    /// Returns the tagged completion status for a response line, if present.
    public static func completionStatus(in line: String, tag: String) -> Completion? {
        let fields = line.split(whereSeparator: \.isWhitespace)
        guard fields.count >= 2, fields[0] == Substring(tag) else { return nil }
        switch fields[1].uppercased() {
        case "OK": return .ok
        case "NO": return .no
        case "BAD": return .bad
        default: return nil
        }
    }

    public enum Completion: Equatable {
        case ok
        case no
        case bad
    }

    private static func quote(_ value: String) -> String {
        "\"" + value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func isValidTag(_ tag: String) -> Bool {
        !tag.isEmpty && tag.unicodeScalars.allSatisfy {
            (65...90).contains(Int($0.value))
                || (97...122).contains(Int($0.value))
                || (48...57).contains(Int($0.value))
                || $0.value == 45
        }
    }

    private static func containsLineBreak(_ value: String) -> Bool {
        value.unicodeScalars.contains { $0.value == 10 || $0.value == 13 }
    }
}

public enum ICloudIMAPError: Error, Equatable {
    case invalidCommand
    case authenticationRejected
    case serverRejectedCommand
    case connectionFailed
    case tlsNegotiationFailed
    case malformedResponse
}

public struct ICloudMessageFlags: Equatable, Sendable {
    public let uid: String
    public let isUnread: Bool
    public let isFlagged: Bool
    public init(uid: String, isUnread: Bool, isFlagged: Bool) { self.uid = uid; self.isUnread = isUnread; self.isFlagged = isFlagged }
}

public enum ICloudMailboxDestination: String, Sendable {
    case archive = "Archive"
    case trash = "Deleted Messages"
}

public enum ICloudStoreFlag: String, Sendable {
    case seen = "Seen"
    case flagged = "Flagged"
}
