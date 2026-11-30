import Foundation
import CFNetwork
import Darwin

/// SMTP socket transport backed by CFStream so STARTTLS can be enabled on
/// the already-open TCP socket after the server accepts the STARTTLS command.
public final class ICloudSMTPStreamTransport: ICloudSMTPLineTransport, @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.maily.smtp.stream")
    private var input: InputStream?
    private var output: OutputStream?
    private var receiveBuffer = Data()
    private var tlsEnabled = false

    public init() {}

    public func connect(host: String, port: Int) async throws {
        try await perform {
            guard self.input == nil, self.output == nil,
                  host == ICloudMailConfiguration.smtpHost,
                  port == ICloudMailConfiguration.smtpPort else {
                throw ICloudSMTPError.connectionFailed
            }
            var readStream: Unmanaged<CFReadStream>?
            var writeStream: Unmanaged<CFWriteStream>?
            CFStreamCreatePairWithSocketToHost(kCFAllocatorDefault, host as CFString, UInt32(port), &readStream, &writeStream)
            guard let readStream, let writeStream else { throw ICloudSMTPError.connectionFailed }
            let input = readStream.takeRetainedValue() as InputStream
            let output = writeStream.takeRetainedValue() as OutputStream
            input.open()
            output.open()
            do {
                guard input.streamStatus != .error, output.streamStatus != .error else {
                    throw ICloudSMTPError.connectionFailed
                }
                try Self.configureSocketTimeouts(input: input)
            } catch {
                input.close()
                output.close()
                throw error
            }
            self.input = input
            self.output = output
            self.receiveBuffer.removeAll(keepingCapacity: true)
        }
    }

    public func startTLS() async throws {
        try await perform {
            guard let input = self.input, let output = self.output, !self.tlsEnabled else {
                throw ICloudSMTPError.tlsNegotiationFailed
            }
            // Certificate-chain validation is enabled by default; setting the
            // peer name ensures hostname verification targets Apple's SMTP host.
            let settings: [String: Any] = [
                kCFStreamSSLPeerName as String: "smtp.mail.me.com",
                kCFStreamSSLValidatesCertificateChain as String: true
            ]
            let cfSettings = settings as CFDictionary
            guard CFReadStreamSetProperty(input as CFReadStream, CFStreamPropertyKey(kCFStreamPropertySSLSettings), cfSettings),
                  CFWriteStreamSetProperty(output as CFWriteStream, CFStreamPropertyKey(kCFStreamPropertySSLSettings), cfSettings) else {
                throw ICloudSMTPError.tlsNegotiationFailed
            }
            self.tlsEnabled = true
        }
    }

    public func send(_ data: String) async throws {
        guard let bytes = data.data(using: .utf8) else { throw ICloudSMTPError.connectionFailed }
        try await perform {
            guard let output = self.output else { throw ICloudSMTPError.connectionFailed }
            try Self.writeAll(bytes, to: output)
        }
    }

    public func readLine() async throws -> String {
        try await perform {
            guard let input = self.input else { throw ICloudSMTPError.connectionFailed }
            while true {
                if let newline = self.receiveBuffer.firstIndex(of: 0x0A) {
                    let lineData = self.receiveBuffer[..<newline]
                    self.receiveBuffer.removeSubrange(...newline)
                    let content = lineData.last == 0x0D ? lineData.dropLast() : lineData[...]
                    guard let line = String(data: Data(content), encoding: .utf8) else {
                        throw ICloudSMTPError.malformedResponse
                    }
                    return line
                }
                var bytes = [UInt8](repeating: 0, count: 4096)
                let count = input.read(&bytes, maxLength: bytes.count)
                guard count > 0 else { throw ICloudSMTPError.connectionFailed }
                self.receiveBuffer.append(contentsOf: bytes.prefix(count))
                guard self.receiveBuffer.count <= 1024 * 1024 else {
                    throw ICloudSMTPError.malformedResponse
                }
            }
        }
    }

    public func close() async {
        try? await perform {
            self.input?.close()
            self.output?.close()
            self.input = nil
            self.output = nil
            self.receiveBuffer.removeAll(keepingCapacity: false)
            self.tlsEnabled = false
        }
    }

    private func perform<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do { continuation.resume(returning: try operation()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }

    /// Bounds blocking socket reads and writes so a silent SMTP peer cannot
    /// hold the transport queue indefinitely.
    private static func configureSocketTimeouts(input: InputStream) throws {
        let property = CFReadStreamCopyProperty(
            input as CFReadStream,
            CFStreamPropertyKey.socketNativeHandle
        )
        guard let socketData = property as? Data,
              socketData.count == MemoryLayout<CInt>.size else {
            throw ICloudSMTPError.connectionFailed
        }

        let descriptor = socketData.withUnsafeBytes { rawBuffer -> CInt in
            rawBuffer.load(as: CInt.self)
        }
        var timeout = timeval(tv_sec: 30, tv_usec: 0)
        let timeoutSize = socklen_t(MemoryLayout<timeval>.size)
        let receiveResult = setsockopt(
            descriptor, SOL_SOCKET, SO_RCVTIMEO,
            &timeout, timeoutSize
        )
        let sendResult = setsockopt(
            descriptor, SOL_SOCKET, SO_SNDTIMEO,
            &timeout, timeoutSize
        )
        guard receiveResult == 0, sendResult == 0 else {
            throw ICloudSMTPError.connectionFailed
        }
    }

    private static func writeAll(_ data: Data, to stream: OutputStream) throws {
        try data.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return }
            var offset = 0
            while offset < data.count {
                let written = stream.write(baseAddress.advanced(by: offset), maxLength: data.count - offset)
                guard written > 0 else { throw ICloudSMTPError.connectionFailed }
                offset += written
            }
        }
    }
}
