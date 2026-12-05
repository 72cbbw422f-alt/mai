import Foundation

/// Stores provider-backed mailbox messages in the app's private Application Support directory.
/// Each account has an independent file so one mailbox can never overwrite the other.
public struct MailboxCache {
    private let directoryURL: URL
    private let fileManager: FileManager

    public init(
        directoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.directoryURL = base.appendingPathComponent("Maily/Mailboxes", isDirectory: true)
        }
    }

    public func load(account: MailAccount, identity: String = "") throws -> [MailMessage] {
        let url = fileURL(for: account, identity: identity)
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let messages = try JSONDecoder().decode([MailMessage].self, from: data)
        // Defend against a misplaced or malformed account file.
        return messages.filter { $0.account == account && $0.providerMessageID != nil }
    }

    public func save(_ messages: [MailMessage], account: MailAccount, identity: String = "") throws {
        let providerMessages = messages.filter {
            $0.account == account && $0.providerMessageID != nil
        }
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(providerMessages)
        try data.write(to: fileURL(for: account, identity: identity), options: [.atomic])
    }

    public func remove(account: MailAccount, identity: String = "") throws {
        let url = fileURL(for: account, identity: identity)
        guard fileManager.fileExists(atPath: url.path) else { return }
        try fileManager.removeItem(at: url)
    }

    private func fileURL(for account: MailAccount, identity: String) -> URL {
        let encodedIdentity = Data(identity.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        let suffix = encodedIdentity.isEmpty ? "default" : encodedIdentity
        return directoryURL.appendingPathComponent("\(account.rawValue.lowercased())-\(suffix).mailbox.json")
    }
}
