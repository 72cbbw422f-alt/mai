import SwiftUI

/// Thread reader with expandable messages and a local reply-draft preview.
public struct ConversationDetailView: View {
    public let conversation: MailConversation
    public let onClose: () -> Void
    public let identity: MailAccountIdentity?
    public let replyDraftToOpen: MailReplyMode?
    @State private var expandedMessageIDs: Set<UUID>
    @State private var replyDraft: MailReplyDraft?
    @State private var isReplyPresented = false

    public init(conversation: MailConversation, identity: MailAccountIdentity? = nil, replyDraftToOpen: MailReplyMode? = nil, onClose: @escaping () -> Void) {
        self.conversation = conversation
        self.identity = identity
        self.replyDraftToOpen = replyDraftToOpen
        self.onClose = onClose
        _expandedMessageIDs = State(initialValue: Set(conversation.messages.first.map { [$0.id] } ?? []))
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

                    ForEach(conversation.messages) { message in
                        let isExpanded = expandedMessageIDs.contains(message.id)
                        VStack(alignment: .leading, spacing: 11) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    if isExpanded {
                                        expandedMessageIDs.remove(message.id)
                                    } else {
                                        expandedMessageIDs.insert(message.id)
                                    }
                                }
                            } label: {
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
                                        if let senderEmail = message.senderEmail, !senderEmail.isEmpty {
                                            Text(senderEmail)
                                                .font(.system(size: 11))
                                                .foregroundStyle(MailyPalette.slate)
                                        }
                                        Text("\(message.account.title) · \(message.timeLabel)")
                                            .font(.system(size: 11))
                                            .foregroundStyle(MailyPalette.slate)
                                    }
                                    Spacer()
                                    if message.isUnread {
                                        Circle().fill(MailyPalette.cobalt).frame(width: 7, height: 7)
                                    }
                                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(MailyPalette.slate)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if isExpanded {
                                Text(message.bodyText?.isEmpty == false ? message.bodyText! : message.preview)
                                    .font(.system(size: 14))
                                    .lineSpacing(5)
                                    .foregroundStyle(MailyPalette.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(message.bodyText?.isEmpty == false ? "MESSAGE BODY" : "MESSAGE PREVIEW")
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
                    Text("Messages without a readable provider body show their available preview instead.")
                        .font(.system(size: 11))
                        .foregroundStyle(MailyPalette.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            }
            .background(MailyPalette.porcelain)

            bottomReplyActions
        }
        .background(MailyPalette.paper)
        .sheet(isPresented: $isReplyPresented) {
            if let replyDraft {
                ConversationReplyComposer(draft: replyDraft, identity: identity, onClose: { isReplyPresented = false })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .onAppear {
            if let mode = replyDraftToOpen {
                replyDraft = MailReplyDraft(conversation: conversation, mode: mode, identity: identity)
                isReplyPresented = true
            }
        }
        .preferredColorScheme(.light)
    }

    private var bottomReplyActions: some View {
        HStack(spacing: 10) {
            Button {
                replyDraft = MailReplyDraft(conversation: conversation, mode: .reply, identity: identity)
                isReplyPresented = true
            } label: {
                Label("Reply", systemImage: "arrowshape.turn.up.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(MailyPalette.cobalt, in: Capsule())
            }
            Button {
                replyDraft = MailReplyDraft(conversation: conversation, mode: .replyAll, identity: identity)
                isReplyPresented = true
            } label: {
                Label("Reply all", systemImage: "arrowshape.turn.up.left.2")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(MailyPalette.paper, in: Capsule())
                    .overlay { Capsule().stroke(MailyPalette.rule, lineWidth: 1) }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(MailyPalette.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(MailyPalette.rule).frame(height: 0.5)
        }
    }
}
