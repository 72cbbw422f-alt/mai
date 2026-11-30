import Foundation
import Network

/// Production IMAP transport using Apple's Network framework.
/// NWConnection's TLS parameters use system trust evaluation; certificate
/// validation is not disabled or replaced with a custom trust callback.
public actor ICloudNWIMAPTransport: ICloudIMAPLineTransport {
    private var connection: NWConnection?
    private var connectContinuation: CheckedContinuation<Void, Error>?
    private var lineContinuation: CheckedContinuation<String, Error>?
    private var bytesContinuation: CheckedContinuation<Data, Error>?
    private var requestedByteCount: Int?
    private var receiveBuffer = Data()
    private var isReceiving = false

    public init() {}

    public func connect(host: String, port: Int) async throws {
        guard connection == nil,
              let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw ICloudIMAPError.connectionFailed
        }

        let parameters = NWParameters.tls
        let newConnection = NWConnection(
            host: NWEndpoint.Host(host),
            port: nwPort,
            using: parameters
        )
        connection = newConnection

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connectContinuation = continuation
            newConnection.stateUpdateHandler = { [weak self] state in
                Task { await self?.handleConnectionState(state) }
            }
            newConnection.start(queue: DispatchQueue(label: "app.maily.imap.network"))
        }
    }

    public func send(_ data: String) async throws {
        guard let connection, let bytes = data.data(using: .utf8) else {
            throw ICloudIMAPError.connectionFailed
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(
                content: bytes,
                contentContext: .defaultMessage,
                isComplete: true,
                completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            )
        }
    }

    public func readLine() async throws -> String {
        if let line = takeBufferedLine() { return line }
        guard let connection, !isReceiving, lineContinuation == nil else {
            throw ICloudIMAPError.connectionFailed
        }

        return try await withCheckedThrowingContinuation { continuation in
            lineContinuation = continuation
            receiveMore(from: connection)
        }
    }

    public func readBytes(count: Int) async throws -> Data {
        guard count >= 0, count <= 25 * 1024 * 1024,
              lineContinuation == nil, bytesContinuation == nil else {
            throw ICloudIMAPError.connectionFailed
        }
        if count == 0 { return Data() }
        if receiveBuffer.count >= count {
            let result = Data(receiveBuffer.prefix(count))
            receiveBuffer.removeFirst(count)
            return result
        }
        guard let connection else { throw ICloudIMAPError.connectionFailed }
        return try await withCheckedThrowingContinuation { continuation in
            bytesContinuation = continuation
            requestedByteCount = count
            receiveMore(from: connection)
        }
    }

    public func close() async {
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        isReceiving = false
        if let continuation = connectContinuation {
            connectContinuation = nil
            continuation.resume(throwing: ICloudIMAPError.connectionFailed)
        }
        if let continuation = lineContinuation {
            lineContinuation = nil
            continuation.resume(throwing: ICloudIMAPError.connectionFailed)
        }
        if let continuation = bytesContinuation {
            bytesContinuation = nil
            requestedByteCount = nil
            continuation.resume(throwing: ICloudIMAPError.connectionFailed)
        }
        receiveBuffer.removeAll(keepingCapacity: false)
    }

    private func handleConnectionState(_ state: NWConnection.State) {
        switch state {
        case .ready:
            guard let continuation = connectContinuation else { return }
            connectContinuation = nil
            continuation.resume()
        case .failed:
            let error = ICloudIMAPError.connectionFailed
            if let continuation = connectContinuation {
                connectContinuation = nil
                continuation.resume(throwing: error)
            }
            if let continuation = lineContinuation {
                lineContinuation = nil
                continuation.resume(throwing: error)
            }
            if let continuation = bytesContinuation {
                bytesContinuation = nil
                requestedByteCount = nil
                continuation.resume(throwing: error)
            }
        case .cancelled:
            if let continuation = connectContinuation {
                connectContinuation = nil
                continuation.resume(throwing: ICloudIMAPError.connectionFailed)
            }
            if let continuation = lineContinuation {
                lineContinuation = nil
                continuation.resume(throwing: ICloudIMAPError.connectionFailed)
            }
            if let continuation = bytesContinuation {
                bytesContinuation = nil
                requestedByteCount = nil
                continuation.resume(throwing: ICloudIMAPError.connectionFailed)
            }
        default:
            break
        }
    }

    private func receiveMore(from connection: NWConnection) {
        guard !isReceiving else { return }
        isReceiving = true
        connection.receive(
            minimumIncompleteLength: 1,
            maximumLength: 64 * 1024
        ) { [weak self] data, _, isComplete, error in
            Task {
                await self?.handleReceivedData(data, isComplete: isComplete, error: error, from: connection)
            }
        }
    }

    private func handleReceivedData(
        _ data: Data?,
        isComplete: Bool,
        error: NWError?,
        from connection: NWConnection
    ) {
        isReceiving = false
        if let data, !data.isEmpty {
            receiveBuffer.append(data)
        }

        if let requestedByteCount, receiveBuffer.count >= requestedByteCount,
           let continuation = bytesContinuation {
            let result = Data(receiveBuffer.prefix(requestedByteCount))
            receiveBuffer.removeFirst(requestedByteCount)
            bytesContinuation = nil
            self.requestedByteCount = nil
            continuation.resume(returning: result)
            return
        }

        if lineContinuation != nil, let line = takeBufferedLine() {
            if let continuation = lineContinuation {
                lineContinuation = nil
                continuation.resume(returning: line)
            }
            return
        }

        if let error {
            if let continuation = lineContinuation {
                lineContinuation = nil
                continuation.resume(throwing: error)
            }
            if let continuation = bytesContinuation {
                bytesContinuation = nil
                requestedByteCount = nil
                continuation.resume(throwing: error)
            }
            return
        }

        if isComplete {
            if let continuation = lineContinuation {
                lineContinuation = nil
                continuation.resume(throwing: ICloudIMAPError.malformedResponse)
            }
            if let continuation = bytesContinuation {
                bytesContinuation = nil
                requestedByteCount = nil
                continuation.resume(throwing: ICloudIMAPError.malformedResponse)
            }
            return
        }

        if lineContinuation != nil || bytesContinuation != nil {
            receiveMore(from: connection)
        }
    }

    private func takeBufferedLine() -> String? {
        guard let newline = receiveBuffer.firstIndex(of: 0x0A) else { return nil }
        let lineData = receiveBuffer[..<newline]
        receiveBuffer.removeSubrange(...newline)
        let trimmed = lineData.last == 0x0D ? lineData.dropLast() : lineData[...]
        return String(data: Data(trimmed), encoding: .utf8)
    }
}
