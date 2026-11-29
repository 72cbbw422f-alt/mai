import SwiftUI

/// Stores an iCloud Mail app-specific password in Keychain.
/// Saving credentials does not claim the mailbox is connected; a live IMAP
/// authentication handshake is required before that status can be shown.
public struct ICloudConnectionSettingsView: View {
    @Binding private var emailAddress: String
    @State private var appSpecificPassword = ""
    @State private var hasSavedPassword = false
    @State private var statusMessage: String?
    @State private var isError = false

    private let credentialStore: any MailCredentialStoring

    public init(
        emailAddress: Binding<String>,
        credentialStore: any MailCredentialStoring = KeychainMailCredentialStore()
    ) {
        self._emailAddress = emailAddress
        self.credentialStore = credentialStore
    }

    private var normalizedConfiguration: ICloudMailConfiguration? {
        try? ICloudMailConfiguration(emailAddress: emailAddress)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("name@icloud.com", text: $emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.emailAddress)

            SecureField("App-specific password", text: $appSpecificPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            HStack(spacing: 10) {
                Button {
                    savePassword()
                } label: {
                    Label("Save securely", systemImage: "lock.fill")
                }
                .disabled(normalizedConfiguration == nil || appSpecificPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if hasSavedPassword {
                    Button(role: .destructive) {
                        removePassword()
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            }
            .font(.system(size: 12, weight: .semibold))

            if let statusMessage {
                Label(statusMessage, systemImage: isError ? "exclamationmark.circle" : "checkmark.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isError ? MailyPalette.vermilion : MailyPalette.sage)
            }

            Text("Create an app-specific password in your Apple Account settings. Your regular Apple Account password will not work here. Saving it stores the credential in this device’s Keychain; mailbox connection and sync are not active yet.")
                .font(.system(size: 11))
                .foregroundStyle(MailyPalette.slate)
                .fixedSize(horizontal: false, vertical: true)

            Link(destination: URL(string: "https://account.apple.com/")!) {
                Label("Open Apple Account", systemImage: "arrow.up.right.square")
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .task { restoreCredentialState() }
        .onChange(of: emailAddress) { _, _ in
            restoreCredentialState()
        }
    }

    private func restoreCredentialState() {
        guard normalizedConfiguration != nil else {
            hasSavedPassword = false
            return
        }
        do {
            hasSavedPassword = try credentialStore.read(for: .iCloud, kind: .appPassword) != nil
        } catch {
            hasSavedPassword = false
            statusMessage = "Could not read the saved credential from Keychain."
            isError = true
        }
    }

    private func savePassword() {
        guard let configuration = normalizedConfiguration else {
            statusMessage = "Enter a valid iCloud Mail address."
            isError = true
            return
        }
        let password = appSpecificPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !password.isEmpty else { return }
        do {
            try credentialStore.save(password, for: .iCloud, kind: .appPassword)
            emailAddress = configuration.emailAddress
            appSpecificPassword = ""
            hasSavedPassword = true
            statusMessage = "App-specific password saved in Keychain. Account not connected yet."
            isError = false
        } catch {
            statusMessage = "Could not save the password securely."
            isError = true
        }
    }

    private func removePassword() {
        do {
            try credentialStore.delete(for: .iCloud, kind: .appPassword)
            appSpecificPassword = ""
            hasSavedPassword = false
            statusMessage = "Saved app-specific password removed."
            isError = false
        } catch {
            statusMessage = "Could not remove the saved password."
            isError = true
        }
    }
}
