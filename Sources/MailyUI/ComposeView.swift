import SwiftUI

/// Compose view with provider-backed Gmail and iCloud delivery.
public struct ComposeView: View {
    public let onClose: () -> Void
    public let iCloudEmailAddress: String?

    @AppStorage("maily.gmail.oauth.clientID") private var gmailClientID = ""
    @AppStorage("maily.gmail.oauth.redirectURI") private var gmailRedirectURI = ""
    @AppStorage("maily.gmail.connectedEmail") private var gmailConnectedEmail = ""
    @AppStorage("maily.composeDraft.v1") private var savedDraftJSON = ""
    @State private var recipient = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var selectedAccount: MailAccount = .iCloud
    @State private var isGmailConnected = false
    @State private var isICloudConnected = false
    @State private var isSending = false
    @State private var statusMessage: String?
    @FocusState private var focusedField: Field?

    private struct SavedComposeDraft: Codable {
        var recipient: String
        var subject: String
        var body: String
        var account: String
    }

    private enum Field {
        case recipient
        case subject
        case body
    }

    public init(iCloudEmailAddress: String? = nil, onClose: @escaping () -> Void) {
        self.iCloudEmailAddress = iCloudEmailAddress
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    accountSelector
                    fieldRow(label: "TO", placeholder: "Email address (separate multiple with commas)", text: $recipient)
                        .focused($focusedField, equals: .recipient)
                    Divider().overlay(MailyPalette.rule)
                    fieldRow(label: "SUBJECT", placeholder: "Add a subject", text: $subject)
                        .focused($focusedField, equals: .subject)
                    Divider().overlay(MailyPalette.rule)
                    TextEditor(text: $bodyText)
                        .font(.system(size: 16))
                        .foregroundStyle(MailyPalette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 260)
                        .focused($focusedField, equals: .body)
                        .overlay(alignment: .topLeading) {
                            if bodyText.isEmpty {
                                Text("Write your message…")
                                    .font(.system(size: 16))
                                    .foregroundStyle(MailyPalette.slate.opacity(0.7))
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                    Divider().overlay(MailyPalette.rule)
                    HStack(spacing: 8) {
                        Image(systemName: statusMessage == nil ? "info.circle" : "exclamationmark.circle")
                        Text(statusMessage ?? accountStatusText)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(statusMessage == nil ? MailyPalette.slate : MailyPalette.vermilion)
                    .padding(.vertical, 16)
                }
                .padding(.horizontal, 22)
            }
            .background(MailyPalette.porcelain)
            bottomBar
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
        .task {
            restoreConnectionStates()
            restoreDraft()
            // A saved draft may point to an account that has since been disconnected.
            // Prefer an available provider instead of restoring an unusable sender.
            if selectedAccount == .iCloud && !isICloudConnected && isGmailConnected {
                selectedAccount = .gmail
            } else if selectedAccount == .gmail && !isGmailConnected && isICloudConnected {
                selectedAccount = .iCloud
            }
        }
        .onChange(of: recipient) { _, _ in persistDraft() }
        .onChange(of: subject) { _, _ in persistDraft() }
        .onChange(of: bodyText) { _, _ in persistDraft() }
        .onChange(of: selectedAccount) { _, _ in persistDraft() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Button("Cancel", action: onClose)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(MailyPalette.slate)
            Spacer()
            Text("New message")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(MailyPalette.ink)
            Spacer()
            Image(systemName: "paperplane")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(MailyPalette.slate.opacity(0.45))
                .frame(width: 52, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(MailyPalette.paper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(MailyPalette.rule).frame(height: 0.5)
        }
    }

    private var accountSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SEND FROM")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.3)
                .foregroundStyle(MailyPalette.slate)
            HStack(spacing: 8) {
                ForEach(MailAccount.allCases) { account in
                    Button {
                        selectedAccount = account
                        statusMessage = nil
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: account == .iCloud ? "cloud" : "envelope")
                            Text(account.title)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selectedAccount == account ? MailyPalette.porcelain : MailyPalette.ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(selectedAccount == account ? MailyPalette.cobalt : MailyPalette.paper, in: Capsule())
                        .overlay {
                            Capsule().stroke(selectedAccount == account ? Color.clear : MailyPalette.rule, lineWidth: 1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 18)
    }

    private func fieldRow(label: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(MailyPalette.slate)
                .frame(width: 58, alignment: .leading)
            TextField(placeholder, text: text)
                .font(.system(size: 15))
                .foregroundStyle(MailyPalette.ink)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(label == "TO")
                .keyboardType(label == "TO" ? .emailAddress : .default)
                #endif
        }
        .padding(.vertical, 17)
    }

    private var parsedRecipients: [MailAddress] {
        recipient
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { MailAddress(name: "", email: $0) }
    }

    private var canSend: Bool {
        (selectedAccount == .gmail ? isGmailConnected : isICloudConnected) &&
        !isSending &&
        !parsedRecipients.isEmpty &&
        parsedRecipients.allSatisfy { $0.email.map(MailAddress.isValidEmailAddress) == true } &&
        !subject.contains(where: \.isNewline)
    }

    private var accountStatusText: String {
        if selectedAccount == .iCloud {
            if iCloudEmailAddress?.isEmpty != false { return "Add your iCloud address in More → Accounts." }
            return isICloudConnected ? "Sending from \(iCloudEmailAddress ?? "iCloud")" : "Save an iCloud app-specific password in More → Accounts."
        }
        if !isGmailConnected {
            return "Connect Gmail in More → Accounts before sending."
        }
        return "Sending from \(gmailConnectedEmail)"
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Label("Close draft", systemImage: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(MailyPalette.paper, in: Capsule())
                    .overlay { Capsule().stroke(MailyPalette.rule, lineWidth: 1) }
            }
            Button {
                Task { await send() }
            } label: {
                HStack(spacing: 8) {
                    if isSending { ProgressView().tint(.white) }
                    Label(isSending ? "Sending…" : "Send", systemImage: "paperplane.fill")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(canSend ? MailyPalette.cobalt : MailyPalette.slate.opacity(0.35), in: Capsule())
            }
            .disabled(!canSend)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(MailyPalette.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(MailyPalette.rule).frame(height: 0.5)
        }
    }

    private func restoreDraft() {
        guard !savedDraftJSON.isEmpty,
              let data = savedDraftJSON.data(using: .utf8),
              let draft = try? JSONDecoder().decode(SavedComposeDraft.self, from: data) else { return }
        recipient = draft.recipient
        subject = draft.subject
        bodyText = draft.body
        selectedAccount = MailAccount(rawValue: draft.account) ?? selectedAccount
    }

    private func persistDraft() {
        let draft = SavedComposeDraft(
            recipient: recipient,
            subject: subject,
            body: bodyText,
            account: selectedAccount.rawValue
        )
        guard let data = try? JSONEncoder().encode(draft),
              let json = String(data: data, encoding: .utf8) else { return }
        savedDraftJSON = json
    }

    private func restoreConnectionStates() {
        isGmailConnected = GmailCredentialManager().hasCredentials() && !gmailConnectedEmail.isEmpty
        let hasAddress = iCloudEmailAddress.flatMap { try? ICloudMailConfiguration(emailAddress: $0) } != nil
        let hasPassword = (try? KeychainMailCredentialStore().read(for: .iCloud, kind: .appPassword))?.isEmpty == false
        isICloudConnected = hasAddress && hasPassword
    }

    @MainActor
    private func send() async {
        guard canSend else { return }
        if selectedAccount == .gmail {
            guard let redirect = URL(string: gmailRedirectURI), redirect.scheme != nil else { return }
        }
        isSending = true
        statusMessage = nil
        defer { isSending = false }

        do {
            let outgoing = MailOutgoingMessage(
                account: selectedAccount,
                to: parsedRecipients,
                subject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
                body: bodyText
            )
            switch selectedAccount {
            case .gmail:
                guard let redirect = URL(string: gmailRedirectURI) else { throw MailProviderError.invalidAccount }
                let configuration = GmailOAuthConfiguration(clientID: gmailClientID, redirectURI: redirect)
                try await GmailProvider(configuration: configuration).send(outgoing)
            case .iCloud:
                guard let address = iCloudEmailAddress,
                      let configuration = try? ICloudMailConfiguration(emailAddress: address) else {
                    throw MailProviderError.invalidAccount
                }
                let provider = ICloudProvider(
                    configuration: configuration,
                    makeSMTPTransport: { ICloudSMTPStreamTransport() }
                )
                try await provider.send(outgoing)
            }
            savedDraftJSON = ""
            onClose()
        } catch {
            statusMessage = "Could not send: \(error.localizedDescription)"
        }
    }
}
