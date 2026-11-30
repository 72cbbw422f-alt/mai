import SwiftUI

/// Local drafts collected from the new-message and conversation-reply composers.
public struct DraftsView: View {
    public let messages: [MailMessage]
    public let onOpenConversation: (MailConversation, MailReplyMode) -> Void
    public let onCompose: () -> Void
    public let onClose: () -> Void

    @AppStorage("maily.composeDraft.v1") private var composeDraftJSON = ""
    @AppStorage("maily.replyDrafts.v1") private var replyDraftsJSON = ""

    private struct ComposeDraft: Decodable {
        let recipient: String
        let subject: String
        let body: String
        let account: String
    }

    private struct ReplyDraft: Codable {
        struct Recipient: Codable {
            let name: String
            let email: String?
        }
        let body: String
        let recipients: [Recipient]
    }

    private struct ReplyEntry: Identifiable {
        let id: String
        let account: MailAccount
        let threadID: String
        let mode: MailReplyMode
        let draft: ReplyDraft
    }

    private var composeDraft: ComposeDraft? {
        guard let data = composeDraftJSON.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ComposeDraft.self, from: data)
    }

    private var replyEntries: [ReplyEntry] {
        guard let data = replyDraftsJSON.data(using: .utf8),
              let stored = try? JSONDecoder().decode([String: ReplyDraft].self, from: data) else { return [] }
        return stored.compactMap { key, draft in
            let parts = key.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3,
                  let account = MailAccount(rawValue: parts[0]),
                  let mode = MailReplyMode(rawValue: parts[2]) else { return nil }
            return ReplyEntry(id: key, account: account, threadID: parts[1], mode: mode, draft: draft)
        }.sorted { $0.id < $1.id }
    }

    private var draftCount: Int {
        (composeDraft == nil ? 0 : 1) + replyEntries.count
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
                    Text("MAIL")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(MailyPalette.slate)
                    Text("Drafts")
                        .font(.system(size: 27, weight: .bold, design: .serif))
                        .foregroundStyle(MailyPalette.ink)
                }
                Spacer()
                Button(action: onCompose) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(MailyPalette.cobalt)
                        .frame(width: 42, height: 42)
                }
                .accessibilityLabel("New message")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(MailyPalette.paper)

            ScrollView {
                LazyVStack(spacing: 10) {
                    HStack {
                        Text("SAVED LOCALLY")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(MailyPalette.slate)
                        Spacer()
                        Text("\(draftCount) DRAFTS")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(1)
                            .foregroundStyle(MailyPalette.slate)
                    }
                    .padding(.bottom, 4)

                    if let draft = composeDraft {
                        draftRow(
                            icon: "square.and.pencil",
                            title: draft.subject.isEmpty ? "New message" : draft.subject,
                            subtitle: [MailAccount(rawValue: draft.account)?.title ?? draft.account, draft.recipient, draft.body]
                                .filter { !$0.isEmpty }.joined(separator: " · "),
                            onOpen: onCompose,
                            onDelete: { composeDraftJSON = "" }
                        )
                    }

                    ForEach(replyEntries) { entry in
                        let conversation = MailConversation.group(messages).first {
                            $0.account == entry.account && $0.threadID == entry.threadID
                        }
                        draftRow(
                            icon: "arrowshape.turn.up.left",
                            title: entry.draft.body.isEmpty ? entry.mode.title : String(entry.draft.body.prefix(72)),
                            subtitle: "\(entry.account.title) · \(entry.mode.title) · \(entry.draft.recipients.map { $0.email ?? $0.name }.joined(separator: ", "))",
                            onOpen: {
                                if let conversation { onOpenConversation(conversation, entry.mode) }
                            },
                            onDelete: { removeReplyDraft(entry.id) },
                            unavailable: conversation == nil
                        )
                    }

                    if draftCount == 0 {
                        VStack(spacing: 12) {
                            Image(systemName: "tray")
                                .font(.system(size: 30, weight: .light))
                                .foregroundStyle(MailyPalette.slate)
                            Text("No drafts")
                                .font(.system(size: 19, weight: .bold, design: .serif))
                                .foregroundStyle(MailyPalette.ink)
                            Text("Unfinished messages and replies will appear here.")
                                .font(.system(size: 12))
                                .foregroundStyle(MailyPalette.slate)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 70)
                    }
                }
                .padding(20)
            }
            .background(MailyPalette.porcelain)
        }
        .background(MailyPalette.paper)
        .preferredColorScheme(.light)
    }

    private func draftRow(
        icon: String,
        title: String,
        subtitle: String,
        onOpen: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        unavailable: Bool = false
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(MailyPalette.cobalt)
                .frame(width: 38, height: 38)
                .background(MailyPalette.cobalt.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MailyPalette.ink)
                        .lineLimit(1)
                    Text(unavailable ? "Conversation no longer in this inbox" : subtitle.isEmpty ? "No message text yet" : subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(MailyPalette.slate)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(unavailable)
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 14))
                    .foregroundStyle(MailyPalette.slate)
                    .frame(width: 34, height: 38)
            }
            .accessibilityLabel("Delete draft")
        }
        .padding(13)
        .background(MailyPalette.paper, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).stroke(MailyPalette.rule, lineWidth: 0.8) }
    }

    private func removeReplyDraft(_ key: String) {
        var stored = (try? JSONDecoder().decode([String: ReplyDraft].self, from: Data(replyDraftsJSON.utf8))) ?? [:]
        stored.removeValue(forKey: key)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        replyDraftsJSON = String(decoding: data, as: UTF8.self)
    }
}
