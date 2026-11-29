import SwiftUI

/// Read-only threaded preview. Full message bodies will replace previews after provider integration.
public struct ConversationDetailView: View {
    public let conversation: MailConversation
    public let onClose: () -> Void

    public init(conversation: MailConversation, onClose: @escaping () -> Void) {
        self.conversation = conversation
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MailyPalette.ink)
                        .frame(width: 42, height: 42)
                }
                Spacer()
                VStack(spacing: 3) {
                    Text("CONVERSATION")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(MailyPalette.slate)
                    Text("\(conversation.messageCount) messages")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(MailyPalette.ink)
                }
                Spacer()
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(MailyPalette.paper)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(conversation.latestMessage.subject)
                        .font(.system(size: 29, weight: .bold, design: .serif))
                        .tracking(-0.7)
                        .foregroundStyle(MailyPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 4)

                    ForEach(Array(conversation.messages.enumerated()), id: \.element.id) { index, message in
                        VStack(alignment: .leading, spacing: 11) {
                            HStack(spacing: 10) {
                                ZStack {
                                    Circle().fill(MailyPalette.cobalt.opacity(0.10))
                                    Text(message.initials)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(MailyPalette.ink)
                                }
                                .frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(message.sender)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(MailyPalette.ink)
                                    Text("\(message.account.title) · \(message.timeLabel)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(MailyPalette.slate)
                                }
                                Spacer()
                                if message.isUnread {
                                    Circle().fill(MailyPalette.cobalt).frame(width: 7, height: 7)
                                }
                            }
                            Text(message.preview)
                                .font(.system(size: 14))
                                .lineSpacing(5)
                                .foregroundStyle(MailyPalette.ink)
                            if index < conversation.messages.count - 1 {
                                Text("MESSAGE PREVIEW")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .tracking(1)
                                    .foregroundStyle(MailyPalette.slate)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MailyPalette.paper, in: RoundedRectangle(cornerRadius: 14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(MailyPalette.rule, lineWidth: 0.8)
                        }
                    }
                    Text("Showing message previews. Full message content and reply actions will be connected to the mailbox provider.")
                        .font(.system(size: 11))
                        .foregroundStyle(MailyPalette.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            }
            .background(MailyPalette.porcelain)
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
    }
}
