import SwiftUI

/// Editable local reply draft. Sending remains disabled until provider delivery is implemented.
public struct ConversationReplyComposer: View {
    public let draft: MailReplyDraft
    public let onClose: () -> Void

    @State private var replyText: String
    @State private var recipients: [MailAddress]
    @State private var newRecipientEmail = ""
    @FocusState private var isBodyFocused: Bool

    public init(draft: MailReplyDraft, onClose: @escaping () -> Void) {
        self.draft = draft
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
                                        .keyboardType(.emailAddress)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .onSubmit(addRecipient)
                                    Button("Add", action: addRecipient)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(MailyPalette.cobalt)
                                        .disabled(!newRecipientEmail.contains("@"))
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
                        Image(systemName: "info.circle")
                        Text("Draft only. Your reply is not sent or saved to the mailbox.")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
                    .padding(.vertical, 16)
                }
                .padding(.horizontal, 22)
            }
            .background(MailyPalette.porcelain)

            HStack(spacing: 12) {
                Button(action: onClose) {
                    Label("Discard", systemImage: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MailyPalette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(MailyPalette.paper, in: Capsule())
                        .overlay { Capsule().stroke(MailyPalette.rule, lineWidth: 1) }
                }
                Button {} label: {
                    Label("Send", systemImage: "paperplane.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(MailyPalette.cobalt.opacity(0.4), in: Capsule())
                }
                .disabled(true)
                .accessibilityHint("Sending is unavailable until an email account is connected.")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(MailyPalette.paper)
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
    }

    private func addRecipient() {
        let email = newRecipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !email.contains(" "), !recipients.contains(where: {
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
