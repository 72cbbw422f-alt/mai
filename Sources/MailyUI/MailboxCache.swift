import Foundation

/// Private, account-scoped mailbox cache. Messages are split into stable UUID shards,
/// so a small inbox change does not require rewriting the entire mailbox.
public struct MailboxCache {
    private let directoryURL: URL
    private let fileManager: FileManager

    public init(directoryURL: URL? = nil, fileManager: FileManager = .default) {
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
        let folder = mailboxDirectory(for: account, identity: identity)
        guard fileManager.fileExists(atPath: folder.path) else { return [] }
        let urls = try fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        var messages: [MailMessage] = []
        for url in urls where url.pathExtension == "json" {
            let data = try Data(contentsOf: url)
            let shard = try JSONDecoder().decode([MailMessage].self, from: data)
            messages.append(contentsOf: shard.filter {
                $0.account == account && $0.providerMessageID != nil
            })
        }
        return messages
    }

    /// Reconciles stable UUID shards. Unchanged shards are left untouched; changed
    /// shards are atomically replaced and obsolete shards are removed.
    public func save(_ messages: [MailMessage], account: MailAccount, identity: String = "") throws {
        let folder = mailboxDirectory(for: account, identity: identity)
        let providerMessages = messages.filter {
            $0.account == account && $0.providerMessageID != nil
        }
        let grouped = Dictionary(grouping: providerMessages, by: shardName(for:))
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let existingURLs = try fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension == "json" }
        let expectedNames = Set(grouped.keys.map { "\($0).json" })

        for (shard, items) in grouped {
            let url = folder.appendingPathComponent("\(shard).json")
            let encoded = try JSONEncoder().encode(items)
            if let current = try? Data(contentsOf: url), current == encoded {
                continue
            }
            try encoded.write(to: url, options: [.atomic])
        }

        for url in existingURLs where !expectedNames.contains(url.lastPathComponent) {
            try fileManager.removeItem(at: url)
        }
    }

    public func remove(account: MailAccount, identity: String = "") throws {
        let folder = mailboxDirectory(for: account, identity: identity)
        guard fileManager.fileExists(atPath: folder.path) else { return }
        try fileManager.removeItem(at: folder)
    }

    private func shardName(for message: MailMessage) -> String {
        let first = message.id.uuidString.prefix(1).lowercased()
        return "shard-\(first)"
    }

    private func mailboxDirectory(for account: MailAccount, identity: String) -> URL {
        let encodedIdentity = Data(identity.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        let suffix = encodedIdentity.isEmpty ? "default" : encodedIdentity
        return directoryURL.appendingPathComponent(
            "\(account.rawValue.lowercased())-\(suffix)",
            isDirectory: true
        )
    }
}
