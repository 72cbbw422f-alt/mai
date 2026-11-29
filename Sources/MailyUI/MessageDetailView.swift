import SwiftUI

/// Editorial message-reading surface. Provider-backed actions are injected by the host app.
public struct MessageDetailView: View {
    public let message: MailMessage
    public let onClose: () -> Void
    public let onReply: () -> Void
    public let onUnsubscribe: () -> Void

    public init(
        message: MailMessage,
        onClose: @escaping () -> Void,
        onReply: @escaping () -> Void = {},
        onUnsubscribe: @escaping () -> Void = {}
    ) {
        self.message = message
        self.onClose = onClose
        self.onReply = onReply
        self.onUnsubscribe = onUnsubscribe
    }

    private var isNewsletter: Bool {
        message.category.localizedCaseInsensitiveContains("newsletter")
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(message.subject)
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .tracking(-0.7)
                        .foregroundStyle(MailyPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    senderBlock

                    if isNewsletter {
                        unsubscribePanel
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        if let bodyText = message.bodyText, !bodyText.isEmpty {
                            Text(bodyText)
                                .textSelection(.enabled)
                        } else {
                            Text(message.preview.isEmpty ? "No message body is available." : message.preview)
                            Text("The provider did not return a readable plain-text body for this message.")
                                .font(.system(size: 12))
                                .foregroundStyle(MailyPalette.slate)
                        }
                    }
                    .font(.system(size: 16))
                    .lineSpacing(6)
                    .foregroundStyle(MailyPalette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)

                    HStack(spacing: 8) {
                        Label(message.account.title, systemImage: message.account == .iCloud ? "cloud" : "envelope")
                        Text("·")
                        Text("Original message")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
                    .padding(.top, 12)
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 36)
            }
            .background(MailyPalette.porcelain)
            bottomActions
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
    }

    private var topBar: some View {
        HStack {
            Button(action: onClose) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(width: 42, height: 42)
            }
            Spacer()
            Text(message.account.title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(MailyPalette.slate)
            Spacer()
            Button {} label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(width: 42, height: 42)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(MailyPalette.paper)
    }

    private var senderBlock: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(message.account == .iCloud
                          ? Color(red: 0.88, green: 0.91, blue: 0.94)
                          : Color(red: 0.91, green: 0.89, blue: 0.84))
                Text(message.initials)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(MailyPalette.ink)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 4) {
                Text(message.sender)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(MailyPalette.ink)
                Text("To you · \(message.timeLabel)")
                    .font(.system(size: 12))
                    .foregroundStyle(MailyPalette.slate)
            }
            Spacer()
            if message.isImportant {
                Image(systemName: "exclamationmark")
                    .foregroundStyle(MailyPalette.vermilion)
            }
            if message.isFlagged {
                Image(systemName: "flag.fill")
                    .foregroundStyle(MailyPalette.cobalt)
                    .accessibilityLabel("Flagged")
            }
            if message.isVIP {
                Image(systemName: "star.fill")
                    .foregroundStyle(MailyPalette.cobalt)
                    .accessibilityLabel("VIP sender")
            }
            if message.needsReply {
                Image(systemName: "arrowshape.turn.up.left.fill")
                    .foregroundStyle(MailyPalette.vermilion)
                    .accessibilityLabel("Needs reply")
            }
            if message.isWaitingForReply {
                Image(systemName: "hourglass")
                    .foregroundStyle(MailyPalette.slate)
                    .accessibilityLabel("Waiting for reply")
            }
            if message.isToDo {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(MailyPalette.slate)
                    .accessibilityLabel("To do")
            }
        }
    }

    private var unsubscribePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "mail.badge")
                    .foregroundStyle(MailyPalette.cobalt)
                Text("MAILING LIST")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(MailyPalette.slate)
            }
            Text("No more emails from this sender?")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MailyPalette.ink)
            Button(action: onUnsubscribe) {
                HStack {
                    Image(systemName: "bell.slash")
                    Text("Unsubscribe")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MailyPalette.cobalt)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(MailyPalette.porcelain, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(MailyPalette.rule, lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            Text("Preview only — the real unsubscribe action will use the sender's verified List-Unsubscribe method when the account is connected.")
                .font(.system(size: 10))
                .foregroundStyle(MailyPalette.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(MailyPalette.paper, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(MailyPalette.rule, lineWidth: 0.8)
        }
    }

    private var bottomActions: some View {
        HStack(spacing: 12) {
            Button(action: onReply) {
                Label("Reply", systemImage: "arrowshape.turn.up.left")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.white)
                    .background(MailyPalette.cobalt, in: Capsule())
            }
            Button {} label: {
                Image(systemName: "arrowshape.turn.up.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(width: 48, height: 48)
                    .background(MailyPalette.paper, in: Circle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(MailyPalette.porcelain)
        .overlay(alignment: .top) {
            Rectangle().fill(MailyPalette.rule).frame(height: 0.5)
        }
    }
}
