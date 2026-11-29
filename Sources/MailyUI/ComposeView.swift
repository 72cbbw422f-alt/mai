import SwiftUI

/// Local compose experience. Sending is intentionally not exposed until a provider is connected.
public struct ComposeView: View {
    public let onClose: () -> Void

    @State private var recipient = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var selectedAccount: MailAccount = .iCloud
    @FocusState private var focusedField: Field?

    private enum Field {
        case recipient
        case subject
        case body
    }

    public init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    private var hasRecipient: Bool {
        recipient.split(separator: ",").contains { value in
            let candidate = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return candidate.contains("@") && candidate.contains(".")
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    accountSelector
                    fieldRow(label: "TO", placeholder: "Name or email address", text: $recipient)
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
                        Image(systemName: "info.circle")
                        Text("Draft preview only. Connect an account to send email.")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
                    .padding(.vertical, 16)
                }
                .padding(.horizontal, 22)
            }
            .background(MailyPalette.porcelain)
            bottomBar
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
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
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(label == "TO")
                .keyboardType(label == "TO" ? .emailAddress : .default)
        }
        .padding(.vertical, 17)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Label("Save preview", systemImage: "square.and.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(MailyPalette.paper, in: Capsule())
                    .overlay { Capsule().stroke(MailyPalette.rule, lineWidth: 1) }
            }
            Button(action: onClose) {
                Label("Send", systemImage: "paperplane.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(MailyPalette.cobalt.opacity(0.45), in: Capsule())
            }
            .disabled(true)
            .accessibilityHint("Sending is unavailable until an email account is connected.")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(MailyPalette.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(MailyPalette.rule).frame(height: 0.5)
        }
    }
}
