import SwiftUI

/// Stores an iCloud Mail app-specific password in Keychain and can verify it
/// with a real TLS-protected IMAP login.
public struct ICloudConnectionSettingsView: View {
    @Binding private var emailAddress: String
    @State private var appSpecificPassword = ""
    @State private var hasSavedPassword = false
    @State private var statusMessage: String?
    @State private var isError = false
    @State private var isConnecting = false
    @AppStorage("maily.icloud.credential.email") private var credentialEmail = ""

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
            SecureField("App-specific password", text: $appSpecificPassword)

            HStack(spacing: 10) {
                Button {
                    savePassword()
                } label: {
                    Label("Save securely", systemImage: "lock.fill")
                }
                .disabled(normalizedConfiguration == nil || appSpecificPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if hasSavedPassword {
                    Button {
                        Task { await verifyConnection() }
                    } label: {
                        if isConnecting {
                            ProgressView()
                        } else {
                            Label("Test connection", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                    .disabled(isConnecting || normalizedConfiguration == nil)
                }

                if hasSavedPassword {
                    Button(role: .destructive) {
                        removePassword()
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    .disabled(isConnecting)
                }
            }
            .font(.system(size: 12, weight: .semibold))

            if let statusMessage {
                Label(statusMessage, systemImage: isError ? "exclamationmark.circle" : "checkmark.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isError ? MailyPalette.vermilion : MailyPalette.sage)
            }

            Text("Create an app-specific password in your Apple Account settings. Your regular Apple Account password will not work here. The password is stored in this device’s Keychain. Test connection verifies a real encrypted IMAP login. Once verified, Maily can retrieve and update mailbox messages from the inbox.")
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
            let hasCredential = try credentialStore.read(for: .iCloud, kind: .appPassword) != nil
            hasSavedPassword = hasCredential && credentialEmail.caseInsensitiveCompare(normalizedConfiguration?.emailAddress ?? "") == .orderedSame
            if hasCredential && !hasSavedPassword {
                statusMessage = "The saved password belongs to another iCloud address. Save the password for this account."
                isError = true
            }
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
            credentialEmail = configuration.emailAddress
            appSpecificPassword = ""
            hasSavedPassword = true
            statusMessage = "App-specific password saved in Keychain. Test the connection to verify it."
            isError = false
        } catch {
            statusMessage = "Could not save the password securely."
            isError = true
        }
    }

    @MainActor
    private func verifyConnection() async {
        guard let configuration = normalizedConfiguration else { return }
        isConnecting = true
        defer { isConnecting = false }

        do {
            guard let password = try credentialStore.read(for: .iCloud, kind: .appPassword),
                  !password.isEmpty else {
                throw MailProviderError.authorizationRequired
            }
            let client = ICloudIMAPClient(transport: ICloudNWIMAPTransport())
            try await client.authenticate(configuration: configuration, appPassword: password)
            await client.disconnect()
            statusMessage = "iCloud Mail login verified. Maily can now sync this inbox."
            isError = false
        } catch ICloudIMAPError.authenticationRejected {
            statusMessage = "Apple rejected the app-specific password. Create a new one and save it again."
            isError = true
        } catch ICloudIMAPError.tlsNegotiationFailed {
            statusMessage = "A secure connection could not be established."
            isError = true
        } catch {
            statusMessage = "Could not connect to iCloud Mail. Check the network and try again."
            isError = true
        }
    }

    private func removePassword() {
        do {
            try credentialStore.delete(for: .iCloud, kind: .appPassword)
            appSpecificPassword = ""
            hasSavedPassword = false
            credentialEmail = ""
            statusMessage = "Saved app-specific password removed."
            isError = false
        } catch {
            statusMessage = "Could not remove the saved password."
            isError = true
        }
    }
}
