#if os(iOS)
import SwiftUI

/// User-configurable Google OAuth settings and live Gmail connection controls.
public struct GmailConnectionSettingsView: View {
    @AppStorage("maily.gmail.oauth.clientID") private var clientID = ""
    @AppStorage("maily.gmail.oauth.redirectURI") private var redirectURI = ""
    @AppStorage("maily.gmail.connectedEmail") private var savedConnectedEmail = ""
    @AppStorage("maily.gmail.needsReauthorization") private var needsReauthorization = false
    @State private var isConnecting = false
    @State private var connectedEmail: String?
    @State private var statusMessage = "Not connected"
    @State private var isConnected = false

    private let onConnected: (String) -> Void
    private let onDisconnected: () -> Void

    public init(
        onConnected: @escaping (String) -> Void = { _ in },
        onDisconnected: @escaping () -> Void = {}
    ) {
        self.onConnected = onConnected
        self.onDisconnected = onDisconnected
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Google OAuth client ID")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                TextField("Paste your iOS OAuth client ID", text: $clientID)
                    .font(.system(size: 13))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Redirect URI")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                TextField("Registered redirect URI", text: $redirectURI)
                    .font(.system(size: 13))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            HStack(spacing: 8) {
                Image(systemName: isConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(isConnected ? MailyPalette.sage : MailyPalette.slate)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isConnected ? (connectedEmail ?? "Connected") : statusMessage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MailyPalette.ink)
                    Text(isConnected ? "Gmail authorization stored securely on this device" : "Requires a registered Google OAuth client")
                        .font(.system(size: 10))
                        .foregroundStyle(MailyPalette.slate)
                }
                Spacer()
            }

            if isConnected {
                Button(role: .destructive) {
                    disconnect()
                } label: {
                    Label("Disconnect Gmail", systemImage: "xmark.circle")
                        .font(.system(size: 13, weight: .semibold))
                }
            } else {
                Button {
                    Task { await connect() }
                } label: {
                    HStack {
                        if isConnecting {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "envelope.badge")
                        }
                        Text(isConnecting ? "Connecting…" : "Connect Gmail")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .foregroundStyle(.white)
                    .background(canConnect ? MailyPalette.cobalt : MailyPalette.slate, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .disabled(!canConnect || isConnecting)
            }

            Text("Maily needs Gmail modify and send access for mailbox actions and outgoing mail. If Gmail was connected before these permissions were added, disconnect it and connect again to approve the updated access.")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(MailyPalette.cobalt)
                .fixedSize(horizontal: false, vertical: true)

            Text("Use the exact redirect URI registered in Google Cloud. The matching URL scheme must also be registered in the iOS app. No client secret belongs in the app.")
                .font(.system(size: 10))
                .foregroundStyle(MailyPalette.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 5)
        .task { restoreConnectionState() }
    }

    private var parsedRedirectURI: URL? {
        URL(string: redirectURI.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var canConnect: Bool {
        !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        parsedRedirectURI?.scheme != nil
    }

    private func restoreConnectionState() {
        guard GmailCredentialManager().hasCredentials(), !savedConnectedEmail.isEmpty else {
            isConnected = false
            connectedEmail = nil
            return
        }
        connectedEmail = savedConnectedEmail
        isConnected = !needsReauthorization
        statusMessage = needsReauthorization ? "Authorization expired · connect again" : "Connected"
    }

    @MainActor
    private func connect() async {
        guard let redirect = parsedRedirectURI else { return }
        isConnecting = true
        statusMessage = "Waiting for Google authorization…"
        defer { isConnecting = false }

        do {
            let coordinator = GmailOAuthCoordinator()
            let configuration = GmailOAuthConfiguration(clientID: clientID, redirectURI: redirect)
            let authorization = try await coordinator.connect(configuration: configuration)
            connectedEmail = authorization.emailAddress
            savedConnectedEmail = authorization.emailAddress
            statusMessage = "Connected"
            needsReauthorization = false
            isConnected = true
            onConnected(authorization.emailAddress)
        } catch {
            statusMessage = error.localizedDescription
            isConnected = false
        }
    }

    @MainActor
    private func disconnect() {
        do {
            try GmailOAuthCoordinator().disconnect()
            connectedEmail = nil
            savedConnectedEmail = ""
            needsReauthorization = false
            isConnected = false
            statusMessage = "Disconnected"
            onDisconnected()
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
#endif
