import SwiftUI

/// Compact inbox representation for messages that share a provider conversation ID.
public struct ConversationPreviewRow: View {
    public let conversation: MailConversation
    public let onOpen: () -> Void

    public init(conversation: MailConversation, onOpen: @escaping () -> Void) {
        self.conversation = conversation
        self.onOpen = onOpen
    }

    private var latest: MailMessage { conversation.latestMessage }

    public var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 13) {
                ZStack {
                    Circle()
                        .fill(conversation.account == .iCloud
                              ? Color(red: 0.88, green: 0.91, blue: 0.94)
                              : Color(red: 0.91, green: 0.89, blue: 0.84))
                    Text(latest.initials)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(MailyPalette.ink)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        if conversation.unreadCount > 0 {
                            Circle().fill(MailyPalette.cobalt).frame(width: 6, height: 6).accessibilityLabel("Unread")
                        }
                        Text(latest.sender)
                            .font(.system(size: 15, weight: conversation.unreadCount > 0 ? .bold : .medium))
                            .foregroundStyle(MailyPalette.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(latest.timeLabel)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(MailyPalette.slate)
                    }

                    HStack(spacing: 7) {
                        Text(latest.subject)
                            .font(.system(size: 13, weight: conversation.unreadCount > 0 ? .semibold : .regular))
                            .foregroundStyle(MailyPalette.ink)
                            .lineLimit(1)
                        Text("\(conversation.messageCount)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(MailyPalette.cobalt)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(MailyPalette.cobalt.opacity(0.09), in: Capsule())
                            .accessibilityLabel("\(conversation.messageCount) messages in conversation")
                    }

                    Text(latest.preview)
                        .font(.system(size: 12))
                        .foregroundStyle(MailyPalette.slate)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(conversation.account.title)
                        Text("·")
                        Text(latest.category)
                        if conversation.unreadCount > 0 {
                            Text("·")
                            Text("\(conversation.unreadCount) unread")
                                .foregroundStyle(MailyPalette.cobalt)
                        }
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 17)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(MailyPalette.rule)
                    .frame(height: 0.5)
                    .padding(.leading, 73)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens this email conversation")
    }
}
