import SwiftUI

/// Reply composer with provider-backed Gmail and iCloud delivery.
public struct ConversationReplyComposer: View {
    public let draft: MailReplyDraft
    public let onClose: () -> Void

    @State private var replyText: String
    @State private var recipients: [MailAddress]
    @State private var newRecipientEmail = ""
    @AppStorage("maily.replyDrafts.v1") private var savedDraftsJSON = ""
    @AppStorage("maily.gmail.oauth.clientID") private var gmailClientID = ""
    @AppStorage("maily.gmail.oauth.redirectURI") private var gmailRedirectURI = ""
    @AppStorage("maily.gmail.connectedEmail") private var gmailConnectedEmail = ""
    @State private var isGmailConnected = false
    @State private var isICloudConnected = false
    private let iCloudEmailAddress: String?
    @State private var isSending = false
    @State private var statusMessage: String?
    @FocusState private var isBodyFocused: Bool

    public init(draft: MailReplyDraft, identity: MailAccountIdentity? = nil, onClose: @escaping () -> Void) {
        self.draft = draft
        self.iCloudEmailAddress = identity?.account == .iCloud ? identity?.emailAddress : nil
        self.onClose = onClose
        _replyText = State(initialValue: draft.body)
        _recipients = State(initialValue: draft.recipients)
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel", action: onClose)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
                Spacer()
                Text(draft.mode.title)
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(MailyPalette.ink)
                Spacer()
                Image(systemName: "paperplane")
                    .foregroundStyle(MailyPalette.slate.opacity(0.45))
                    .frame(width: 52, alignment: .trailing)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .background(MailyPalette.paper)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    detailRow(label: "FROM", value: draft.account.title)
                    Divider().overlay(MailyPalette.rule)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 14) {
                            Text("TO")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(MailyPalette.slate)
                                .frame(width: 58, alignment: .leading)
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(recipients) { recipient in
                                    HStack(spacing: 8) {
                                        Text(recipient.displaySummary)
                                            .font(.system(size: 13))
                                            .foregroundStyle(MailyPalette.ink)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Button {
                                            recipients.removeAll { $0.id == recipient.id }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(MailyPalette.slate.opacity(0.7))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Remove recipient")
                                    }
                                }
                                HStack(spacing: 8) {
                                    Image(systemName: "plus.circle")
                                        .foregroundStyle(MailyPalette.cobalt)
                                    TextField("Add email address", text: $newRecipientEmail)
                                        .font(.system(size: 13))
                                        .onSubmit(addRecipient)
                                    Button("Add", action: addRecipient)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(MailyPalette.cobalt)
                                        .disabled(!MailAddress.isValidEmailAddress(newRecipientEmail))
                                }
                            }
                        }
                    }
                    .padding(.vertical, 17)
                    Divider().overlay(MailyPalette.rule)
                    if draft.mode == .replyAll {
                        Text("Only recipients present in the available message data are included.")
                            .font(.system(size: 11))
                            .foregroundStyle(MailyPalette.slate)
                            .padding(.bottom, 10)
                    }
                    Divider().overlay(MailyPalette.rule)
                    detailRow(label: "SUBJECT", value: draft.subject)
                    Divider().overlay(MailyPalette.rule)

                    TextEditor(text: $replyText)
                        .font(.system(size: 16))
                        .foregroundStyle(MailyPalette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 230)
                        .focused($isBodyFocused)
                        .overlay(alignment: .topLeading) {
                            if replyText.isEmpty {
                                Text("Write your reply…")
                                    .font(.system(size: 16))
                                    .foregroundStyle(MailyPalette.slate.opacity(0.7))
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                        .padding(.top, 12)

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

            HStack(spacing: 12) {
                Button(action: discardDraft) {
                    Label("Discard", systemImage: "trash")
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
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
        .task { restoreDraft(); restoreGmailState() }
        .onChange(of: replyText) { _, _ in persistDraft() }
        .onChange(of: recipients) { _, _ in persistDraft() }
    }

    private var canSend: Bool {
        (draft.account == .gmail ? isGmailConnected : isICloudConnected) &&
        !isSending &&
        !recipients.isEmpty &&
        recipients.allSatisfy { $0.email.map(MailAddress.isValidEmailAddress) == true } &&
        !replyText.isEmpty &&
        !draft.subject.contains(where: \.isNewline)
    }

    private var accountStatusText: String {
        if draft.account == .iCloud {
            if iCloudEmailAddress?.isEmpty != false { return "Add your iCloud address in More → Accounts." }
            return isICloudConnected ? "Replying from \\(iCloudEmailAddress ?? "iCloud")" : "Save an iCloud app-specific password in More → Accounts."
        }
        if !isGmailConnected {
            return "Connect Gmail in More → Accounts before sending."
        }
        return "Replying from \(gmailConnectedEmail)"
    }

    private func restoreGmailState() {
        isGmailConnected = GmailCredentialManager().hasCredentials() && !gmailConnectedEmail.isEmpty
        let hasAddress = iCloudEmailAddress.flatMap { try? ICloudMailConfiguration(emailAddress: $0) } != nil
        let hasPassword = (try? KeychainMailCredentialStore().read(for: .iCloud, kind: .appPassword))?.isEmpty == false
        isICloudConnected = hasAddress && hasPassword
    }

    @MainActor
    private func send() async {
        guard canSend else { return }
        isSending = true
        statusMessage = nil
        defer { isSending = false }

        do {
            let outgoing = MailOutgoingMessage(
                account: draft.account,
                to: recipients,
                subject: draft.subject,
                body: replyText,
                inReplyToThreadID: draft.threadID,
                inReplyToMessageID: draft.inReplyToMessageID
            )
            switch draft.account {
            case .gmail:
                guard let redirect = URL(string: gmailRedirectURI), redirect.scheme != nil else { throw MailProviderError.invalidAccount }
                let configuration = GmailOAuthConfiguration(clientID: gmailClientID, redirectURI: redirect)
                try await GmailProvider(configuration: configuration).send(outgoing)
            case .iCloud:
                guard let address = iCloudEmailAddress,
                      let configuration = try? ICloudMailConfiguration(emailAddress: address) else { throw MailProviderError.invalidAccount }
                let provider = ICloudProvider(configuration: configuration, makeSMTPTransport: { ICloudSMTPStreamTransport() })
                try await provider.send(outgoing)
            }
            removeSavedDraft()
            onClose()
        } catch {
            statusMessage = "Could not send: \(error.localizedDescription)"
        }
    }


    private var draftStorageKey: String {
        "\(draft.account.rawValue)|\(draft.threadID)|\(draft.mode.rawValue)"
    }

    private struct SavedReplyDraft: Codable {
        struct Recipient: Codable {
            let name: String
            let email: String?
        }
        let body: String
        let recipients: [Recipient]
    }

    private func restoreDraft() {
        guard let data = savedDraftsJSON.data(using: .utf8),
              let drafts = try? JSONDecoder().decode([String: SavedReplyDraft].self, from: data),
              let saved = drafts[draftStorageKey] else { return }
        replyText = saved.body
        recipients = saved.recipients.map { MailAddress(name: $0.name, email: $0.email) }
    }

    private func persistDraft() {
        guard !replyText.isEmpty || !recipients.isEmpty else { return }
        var drafts = (try? JSONDecoder().decode([String: SavedReplyDraft].self, from: Data(savedDraftsJSON.utf8))) ?? [:]
        drafts[draftStorageKey] = SavedReplyDraft(
            body: replyText,
            recipients: recipients.map { .init(name: $0.name, email: $0.email) }
        )
        if let data = try? JSONEncoder().encode(drafts) {
            savedDraftsJSON = String(decoding: data, as: UTF8.self)
        }
    }

    private func removeSavedDraft() {
        var drafts = (try? JSONDecoder().decode([String: SavedReplyDraft].self, from: Data(savedDraftsJSON.utf8))) ?? [:]
        drafts.removeValue(forKey: draftStorageKey)
        if let data = try? JSONEncoder().encode(drafts) {
            savedDraftsJSON = String(decoding: data, as: UTF8.self)
        }
    }

    private func discardDraft() {
        removeSavedDraft()
        onClose()
    }

    private func addRecipient() {
        let email = newRecipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailAddress.isValidEmailAddress(email), !recipients.contains(where: {
            $0.email?.caseInsensitiveCompare(email) == .orderedSame
        }) else { return }
        recipients.append(MailAddress(name: email, email: email))
        newRecipientEmail = ""
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(MailyPalette.slate)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: 15))
                .foregroundStyle(MailyPalette.ink)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 17)
    }
}
