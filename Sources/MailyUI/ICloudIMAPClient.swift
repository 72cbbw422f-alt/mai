import Foundation

/// A line-oriented transport. Implementations must provide an encrypted,
/// certificate-validated connection before returning from connect().
public protocol ICloudIMAPLineTransport: Sendable {
    func connect(host: String, port: Int) async throws
    func send(_ data: String) async throws
    func readLine() async throws -> String
    func readBytes(count: Int) async throws -> Data
    func close() async
}

/// Authenticates to iCloud Mail and selects INBOX using tagged IMAP commands.
/// The transport is injected so protocol behavior can be tested without
/// credentials or a live mailbox.
public struct ICloudIMAPClient: Sendable {
    private let transport: any ICloudIMAPLineTransport

    public init(transport: any ICloudIMAPLineTransport) {
        self.transport = transport
    }

    public func authenticate(configuration: ICloudMailConfiguration, appPassword: String) async throws {
        guard !appPassword.isEmpty else { throw ICloudIMAPError.authenticationRejected }
        do {
            try await transport.connect(
                host: ICloudMailConfiguration.imapHost,
                port: ICloudMailConfiguration.imapPort
            )
            let greeting = try await transport.readLine()
            guard greeting.uppercased().hasPrefix("* OK") else {
                throw ICloudIMAPError.malformedResponse
            }

            try await execute(.capability, tag: "M001")
            try await execute(.login(username: configuration.username, password: appPassword), tag: "M002")
            try await execute(.selectInbox, tag: "M003")
        } catch {
            await transport.close()
            throw error
        }
    }

    /// Returns the UIDs currently present in INBOX. Call after authenticate().
    public func fetchInboxUIDs() async throws -> [String] {
        let wireCommand = try ICloudIMAPProtocol.encode(.uidSearchAll, tag: "M005")
        try await transport.send(wireCommand)
        var uids: [String] = []
        while true {
            let line = try await transport.readLine()
            if let results = ICloudIMAPProtocol.searchResults(in: line) {
                uids = results
            }
            guard let completion = ICloudIMAPProtocol.completionStatus(in: line, tag: "M005") else {
                continue
            }
            switch completion {
            case .ok: return uids
            case .no, .bad: throw ICloudIMAPError.serverRejectedCommand
            }
        }
    }

    /// Returns only UIDs at or above the next expected UID.
    /// Use this when a caller has a trustworthy high-water mark from the same UIDVALIDITY epoch.
    public func fetchInboxUIDs(after highestKnownUID: String) async throws -> [String] {
        guard let value = UInt64(highestKnownUID), value < UInt64.max else {
            throw ICloudIMAPError.invalidCommand
        }
        let nextUID = String(value + 1)
        let wireCommand = try ICloudIMAPProtocol.encode(.uidSearchFrom(uid: nextUID), tag: "M005")
        try await transport.send(wireCommand)
        var uids: [String] = []
        while true {
            let line = try await transport.readLine()
            if let results = ICloudIMAPProtocol.searchResults(in: line) {
                uids = results
            }
            guard let completion = ICloudIMAPProtocol.completionStatus(in: line, tag: "M005") else { continue }
            switch completion {
            case .ok: return uids
            case .no, .bad: throw ICloudIMAPError.serverRejectedCommand
            }
        }
    }

    /// Fetches server-side read and flag state for all messages in INBOX.
    public func fetchInboxFlags() async throws -> [ICloudMessageFlags] {
        try await fetchInboxFlags(uids: nil)
    }

    /// Fetches flags only for UIDs already cached locally or downloaded in this sync.
    /// This avoids transferring flag metadata for an entire, potentially huge mailbox.
    public func fetchInboxFlags(uids: [String]?) async throws -> [ICloudMessageFlags] {
        let normalizedUIDs = uids.map { Array(Set($0)).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) } }
        if let normalizedUIDs, normalizedUIDs.isEmpty { return [] }
        let batches: [[String]?]
        if let normalizedUIDs {
            batches = stride(from: 0, to: normalizedUIDs.count, by: 200).map {
                Array(normalizedUIDs[$0..<min($0 + 200, normalizedUIDs.count)])
            }
        } else {
            batches = [nil]
        }

        var results: [ICloudMessageFlags] = []
        for (index, batch) in batches.enumerated() {
            let tag = batch == nil ? "M007" : "M007-\(index)"
            let command: ICloudIMAPProtocol.Command = if let batch {
                .uidFetchFlags(uids: batch)
            } else {
                .uidFetchFlagsAll
            }
            let wireCommand = try ICloudIMAPProtocol.encode(command, tag: tag)
            try await transport.send(wireCommand)
            while true {
                let line = try await transport.readLine()
                if let result = ICloudIMAPProtocol.flagResult(in: line) { results.append(result) }
                guard let completion = ICloudIMAPProtocol.completionStatus(in: line, tag: tag) else { continue }
                switch completion {
                case .ok: break
                case .no, .bad: throw ICloudIMAPError.serverRejectedCommand
                }
                break
            }
        }
        return results
    }
    /// Sets or clears a server-side IMAP system flag for one message UID.
    public func setFlag(uid: String, flag: ICloudStoreFlag, enabled: Bool) async throws {
        try await execute(.uidStoreFlag(uid: uid, flag: flag, enabled: enabled), tag: "M008")
    }

    /// Moves one message out of INBOX using the server's IMAP MOVE extension.
    public func move(uid: String, to destination: ICloudMailboxDestination) async throws {
        try await execute(.uidMove(uid: uid, destination: destination), tag: "M009")
    }

    /// Fetches RFC 5322 headers and text section as exact IMAP literals.
    public func fetchMessageParts(uid: String) async throws -> (headers: Data, body: Data) {
        let wireCommand = try ICloudIMAPProtocol.encode(.uidFetchEnvelopeAndBody(uid: uid), tag: "M006")
        try await transport.send(wireCommand)
        var literals: [Data] = []
        while true {
            let line = try await transport.readLine()
            if let byteCount = ICloudIMAPProtocol.literalByteCount(in: line) {
                let literal = try await transport.readBytes(count: byteCount)
                literals.append(literal)
            }
            guard let completion = ICloudIMAPProtocol.completionStatus(in: line, tag: "M006") else {
                continue
            }
            switch completion {
            case .ok:
                guard literals.count >= 2 else { throw ICloudIMAPError.malformedResponse }
                return (headers: literals[0], body: literals[1])
            case .no, .bad: throw ICloudIMAPError.serverRejectedCommand
            }
        }
    }

    /// Fetches a message and parses its RFC 5322 headers while retaining raw body bytes.
    public func fetchParsedMessage(uid: String) async throws -> (headers: ICloudRFC822Headers, body: Data) {
        let parts = try await fetchMessageParts(uid: uid)
        return (headers: try ICloudRFC822Headers(data: parts.headers), body: parts.body)
    }

    public func disconnect() async {
        do {
            try await execute(.logout, tag: "M004")
        } catch {
            // Closing the encrypted transport is still required if LOGOUT fails.
        }
        await transport.close()
    }

    private func execute(_ command: ICloudIMAPProtocol.Command, tag: String) async throws {
        let wireCommand = try ICloudIMAPProtocol.encode(command, tag: tag)
        try await transport.send(wireCommand)

        while true {
            let line = try await transport.readLine()
            guard let completion = ICloudIMAPProtocol.completionStatus(in: line, tag: tag) else {
                continue
            }
            switch completion {
            case .ok:
                return
            case .no:
                if case .login = command {
                    throw ICloudIMAPError.authenticationRejected
                }
                throw ICloudIMAPError.serverRejectedCommand
            case .bad:
                throw ICloudIMAPError.serverRejectedCommand
            }
        }
    }
}
