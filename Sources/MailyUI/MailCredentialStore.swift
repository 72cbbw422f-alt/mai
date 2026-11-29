import Foundation
import Security

public enum MailCredentialKind: String, CaseIterable {
    case accessToken
    case refreshToken
    case appPassword
    case accessTokenExpiresAt
}

public enum MailCredentialStoreError: Error, Equatable {
    case keychainFailure(Int32)
}

/// Secure storage contract. Credentials are deliberately kept separate from
/// account identity and connection metadata.
public protocol MailCredentialStoring {
    func save(_ credential: String, for account: MailAccount, kind: MailCredentialKind) throws
    func read(for account: MailAccount, kind: MailCredentialKind) throws -> String?
    func delete(for account: MailAccount, kind: MailCredentialKind) throws
}

/// Keychain-backed credential storage for iOS and macOS.
/// The service name is stable across app launches; account and credential kind
/// form the item key. No credential values are logged or exposed in errors.
public struct KeychainMailCredentialStore: MailCredentialStoring {
    private let service: String

    public init(service: String = "app.maily.ios.mail-credentials") {
        self.service = service
    }

    public func save(_ credential: String, for account: MailAccount, kind: MailCredentialKind) throws {
        guard let data = credential.data(using: .utf8) else {
            throw MailCredentialStoreError.keychainFailure(errSecParam)
        }

        let key = itemKey(account: account, kind: kind)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw MailCredentialStoreError.keychainFailure(updateStatus)
        }

        var insert = query
        attributes.forEach { insert[$0.key] = $0.value }
        let addStatus = SecItemAdd(insert as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw MailCredentialStoreError.keychainFailure(addStatus)
        }
    }

    public func read(for account: MailAccount, kind: MailCredentialKind) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemKey(account: account, kind: kind),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            throw MailCredentialStoreError.keychainFailure(status)
        }
        return value
    }

    public func delete(for account: MailAccount, kind: MailCredentialKind) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemKey(account: account, kind: kind)
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw MailCredentialStoreError.keychainFailure(status)
        }
    }

    private func itemKey(account: MailAccount, kind: MailCredentialKind) -> String {
        "\(account.rawValue).\(kind.rawValue)"
    }
}
