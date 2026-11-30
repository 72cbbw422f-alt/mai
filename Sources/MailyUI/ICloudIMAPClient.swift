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

    /// Fetches the RFC 5322 text section for one UID, preserving literal bytes exactly.
    /// The caller is responsible for MIME decoding after this transport-level read.
    public func fetchMessageBody(uid: String) async throws -> Data {
        let wireCommand = try ICloudIMAPProtocol.encode(.uidFetchEnvelopeAndBody(uid: uid), tag: "M006")
        try await transport.send(wireCommand)
        var body = Data()
        var receivedLiteral = false
        while true {
            let line = try await transport.readLine()
            if let byteCount = ICloudIMAPProtocol.literalByteCount(in: line) {
                let literal = try await transport.readBytes(count: byteCount)
                if !receivedLiteral {
                    body = literal
                    receivedLiteral = true
                }
            }
            guard let completion = ICloudIMAPProtocol.completionStatus(in: line, tag: "M006") else {
                continue
            }
            switch completion {
            case .ok:
                guard receivedLiteral else { throw ICloudIMAPError.malformedResponse }
                return body
            case .no, .bad: throw ICloudIMAPError.serverRejectedCommand
            }
        }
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
