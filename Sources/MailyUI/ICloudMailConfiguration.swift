import Foundation

/// Connection parameters for Apple's public iCloud Mail IMAP/SMTP endpoints.
/// Authentication uses the mailbox address and an Apple app-specific password;
/// the password itself must only be stored in Keychain.
public struct ICloudMailConfiguration: Equatable, Sendable {
    public static let imapHost = "imap.mail.me.com"
    public static let imapPort = 993
    public static let smtpHost = "smtp.mail.me.com"
    public static let smtpPort = 587

    public let emailAddress: String
    public let username: String

    public init(emailAddress: String) throws {
        let normalized = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard MailAddress.isValidEmailAddress(normalized),
              normalized.hasSuffix("@icloud.com")
                || normalized.hasSuffix("@me.com")
                || normalized.hasSuffix("@mac.com") else {
            throw MailProviderError.invalidAccount
        }
        self.emailAddress = normalized
        self.username = normalized
    }

    /// iCloud Mail requires an app-specific password for third-party mail clients.
    public static let credentialKind: MailCredentialKind = .appPassword
}
