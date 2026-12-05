import SwiftUI
import UserNotifications

public struct InboxView: View {
    @State private var selectedScope: InboxScope = .all
    @State private var messages = Self.previewMessages
    @State private var hasRestoredMailboxCache = false
    @State private var selectedMessage: MailMessage?
    @State private var selectedConversation: MailConversation?
    @State private var replyDraftModeToOpen: MailReplyMode?
    @State private var undoMessage: MailMessage?
    @State private var undoIndex: Int?
    @State private var undoTitle = "Message moved"
    @State private var isSearchPresented = false
    @State private var searchQuery = ""
    @State private var isComposePresented = false
    @State private var isDraftsPresented = false
    @State private var isSwipeSettingsPresented = false
    @State private var isAccountSettingsPresented = false
    @State private var isLaterPresented = false
    @State private var snoozedMessages: [SnoozedMail] = []
    @AppStorage("maily.snoozedMessages.v1") private var snoozedMessagesJSON = ""
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("maily.accountIdentities.v1") private var accountIdentityJSON = ""
    @AppStorage("maily.gmail.oauth.clientID") private var gmailClientID = ""
    @AppStorage("maily.gmail.oauth.redirectURI") private var gmailRedirectURI = ""
    @AppStorage("maily.gmail.historyID") private var gmailHistoryID = ""
    @AppStorage("maily.gmail.needsReauthorization") private var gmailNeedsReauthorization = false
    @AppStorage("maily.icloud.credential.email") private var iCloudCredentialEmail = ""
    @State private var isGmailSyncing = false
    @State private var gmailSyncMessage: String?
    @State private var isICloudSyncing = false
    @State private var iCloudSyncMessage: String?
    @State private var accountIdentities: [MailAccount: String] = [:]
    @AppStorage("maily.swipeConfigurations.v1") private var swipeConfigurationJSON = ""
    @State private var swipeConfigurations: [MailAccount: MailSwipeConfiguration] = [
        .iCloud: .standard,
        .gmail: .standard
    ]

    public init() {}

    private var unreadMessageCount: Int {
        visibleMessages.filter(\.isUnread).count
    }

    private func messageCount(for scope: InboxScope) -> Int {
        messages.filter { scope.includes($0.account) }.count
    }

    private var visibleMessages: [MailMessage] {
        messages.filter { message in
            guard selectedScope.includes(message.account) else { return false }
            return message.matches(searchQuery: searchQuery)
        }
    }

    public var body: some View {
        presentedInbox
            .animation(.spring(response: 0.3, dampingFraction: 0.86), value: undoMessage != nil)
            .animation(.easeInOut(duration: 0.2), value: isSearchPresented)
            .preferredColorScheme(.light)
    }

    private var inboxLayout: some View {
        VStack(spacing: 0) {
            header
            if isSearchPresented {
                searchField
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            accountPicker
            syncStatus
            messageList
            bottomNavigation
        }
        .background(MailyPalette.paper)
        .overlay(alignment: .bottom) { undoOverlay }
    }

    private var syncStatus: some View {
        VStack(spacing: 5) {
            if isICloudSyncing || iCloudSyncMessage != nil {
                syncStatusRow(
                    account: "iCloud",
                    isSyncing: isICloudSyncing,
                    message: iCloudSyncMessage
                )
            }
            if isGmailSyncing || gmailSyncMessage != nil {
                syncStatusRow(
                    account: "Gmail",
                    isSyncing: isGmailSyncing,
                    message: gmailSyncMessage
                )
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MailyPalette.paper)
    }

    private func statusColor(for message: String?) -> Color {
        let value = message?.lowercased() ?? ""
        let isProblem = ["failed", "could not", "expired", "reconnect", "not configured"].contains { value.contains($0) }
        return isProblem ? MailyPalette.vermilion : MailyPalette.sage
    }

    private func syncStatusRow(account: String, isSyncing: Bool, message: String?) -> some View {
        HStack(spacing: 8) {
            if isSyncing {
                ProgressView().controlSize(.small)
            } else {
                Circle()
                    .fill(statusColor(for: message))
                    .frame(width: 6, height: 6)
            }
            Text(message ?? "\(account) syncing…")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(MailyPalette.slate)
            Spacer(minLength: 0)
        }
    }

    private var messageList: some View {
        // Build the filtered mailbox and thread index once per list evaluation.
        // Keeping these collections local avoids repeatedly filtering and grouping
        // the entire mailbox while SwiftUI evaluates individual row content.
        let filteredMessages = visibleMessages
        let conversations = MailConversation.group(filteredMessages)
        let threadedMessageIDs = Set(conversations.flatMap { $0.messages.map(\.id) })
        let standaloneMessages = filteredMessages.filter { !threadedMessageIDs.contains($0.id) }

        return ScrollView {
            LazyVStack(spacing: 0) {
                sectionHeader(messageCount: filteredMessages.count)
                if filteredMessages.isEmpty {
                    emptySearchState
                } else {
                    ForEach(standaloneMessages) { message in
                        SwipeableMessageRow(
                            message: message,
                            onAction: { action in handle(action, for: message) },
                            onOpen: { open(message) },
                            onSnooze: { wakeAt in snoozeMessage(message, until: wakeAt) },
                            swipeConfiguration: swipeConfigurations[message.account] ?? .standard
                        )
                    }
                    ForEach(conversations) { conversation in
                        ConversationPreviewRow(conversation: conversation) {
                            openConversation(conversation)
                        }
                    }
                }
            }
            .padding(.top, 22)
        }
        .background(MailyPalette.porcelain)
    }

    @ViewBuilder
    private var undoOverlay: some View {
        if undoMessage != nil {
            HStack {
                Text(undoTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                Button("UNDO") { restoreLastMessage() }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(MailyPalette.acid)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
            .background(MailyPalette.ink, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.bottom, 72)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var messageDetailPresentation: some View {
        inboxLayout
            .sheet(item: $selectedMessage) { message in
                MessageDetailView(message: message, onClose: { selectedMessage = nil })
            }
    }

    private var conversationDetailPresentation: some View {
        messageDetailPresentation
            .sheet(item: $selectedConversation) { conversation in
                ConversationDetailView(
                    conversation: conversation,
                    identity: accountIdentities[conversation.account].flatMap { address in
                        MailAddress.isValidEmailAddress(address)
                            ? MailAccountIdentity(account: conversation.account, emailAddress: address)
                            : nil
                    },
                    replyDraftToOpen: replyDraftModeToOpen,
                    onClose: {
                        selectedConversation = nil
                        replyDraftModeToOpen = nil
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
    }

    private var composePresentation: some View {
        conversationDetailPresentation
            .sheet(isPresented: $isComposePresented) {
                ComposeView(iCloudEmailAddress: accountIdentities[.iCloud], onClose: { isComposePresented = false })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
    }

    private var draftsPresentation: some View {
        composePresentation
            .sheet(isPresented: $isDraftsPresented) {
                DraftsView(
                    messages: messages,
                    onOpenConversation: { conversation, mode in
                        isDraftsPresented = false
                        replyDraftModeToOpen = mode
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            selectedConversation = conversation
                        }
                    },
                    onCompose: {
                        isDraftsPresented = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            isComposePresented = true
                        }
                    },
                    onClose: { isDraftsPresented = false }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
    }

    private var swipeSettingsPresentation: some View {
        draftsPresentation
            .sheet(isPresented: $isSwipeSettingsPresented) {
                SwipeSettingsView(configurations: $swipeConfigurations)
            }
    }

    private var accountSettingsPresentation: some View {
        swipeSettingsPresentation
            .sheet(isPresented: $isAccountSettingsPresented) {
                MailAccountSettingsView(
                    identities: $accountIdentities,
                    swipeConfigurations: $swipeConfigurations,
                    onGmailConnected: { _ in Task { await refreshGmailInbox() } },
                    onGmailDisconnected: {
                        messages.removeAll { $0.account == .gmail }
                        try? MailboxCache().remove(account: .gmail, identity: accountIdentities[.gmail] ?? "")
                        gmailSyncMessage = "Gmail disconnected"
                    }
                )
            }
    }

    private var presentedInbox: some View {
        accountSettingsPresentation
            .onAppear {
                loadSwipeConfigurations()
                loadAccountIdentities()
                loadSnoozedMessages()
                restoreMailboxCache()
                wakeDueSnoozedMessages()
                Task {
                    await restoreGmailInboxIfConnected()
                    await restoreICloudInboxIfConnected()
                }
            }
            .onChange(of: swipeConfigurations) { _, newValue in
                saveSwipeConfigurations(newValue)
            }
            .onChange(of: accountIdentities) { _, newValue in
                saveAccountIdentities(newValue)
            }
            .onChange(of: snoozedMessages) { _, newValue in
                saveSnoozedMessages(newValue)
            }
            .onChange(of: messages) { _, newValue in
                guard hasRestoredMailboxCache else { return }
                let cache = MailboxCache()
                for account in MailAccount.allCases {
                    try? cache.save(newValue, account: account, identity: accountIdentities[account] ?? "")
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { wakeDueSnoozedMessages() }
            }
            .sheet(isPresented: $isLaterPresented) {
                LaterView(
                    messages: snoozedMessages,
                    onRestore: restoreSnoozedMessage,
                    onReschedule: rescheduleSnoozedMessage,
                    onClose: { isLaterPresented = false }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
    }

    /// Restore the last known provider-backed inbox before attempting network sync.
    /// Demo rows remain available for accounts that have never been connected.
    private func restoreMailboxCache() {
        let cache = MailboxCache()
        for account in MailAccount.allCases {
            let identity = accountIdentities[account] ?? ""
            guard let cached = try? cache.load(account: account, identity: identity), !cached.isEmpty else { continue }
            messages.removeAll { $0.account == account }
            messages.append(contentsOf: cached)
        }
        hasRestoredMailboxCache = true
    }

    @MainActor
    private func restoreGmailInboxIfConnected() async {
        let manager = GmailCredentialManager()
        guard manager.hasCredentials(),
              !gmailNeedsReauthorization,
              !gmailClientID.isEmpty,
              let redirect = URL(string: gmailRedirectURI),
              redirect.scheme != nil else { return }
        await refreshGmailInbox()
    }

    @MainActor
    private func restoreICloudInboxIfConnected() async {
        guard let address = accountIdentities[.iCloud],
              address.caseInsensitiveCompare(iCloudCredentialEmail) == .orderedSame,
              (try? KeychainMailCredentialStore().read(for: .iCloud, kind: .appPassword)) != nil else { return }
        await refreshICloudInbox(address: address)
    }

    @MainActor
    private func refreshICloudInbox(address: String) async {
        guard let configuration = try? ICloudMailConfiguration(emailAddress: address) else {
            iCloudSyncMessage = "Enter a valid iCloud Mail address in account settings"
            return
        }
        isICloudSyncing = true
        defer { isICloudSyncing = false }

        do {
            let provider = ICloudProvider(configuration: configuration)
            let existingIDs = Set(messages.filter { $0.account == .iCloud }
                .compactMap(\.providerMessageID))
            let delta = try await provider.fetchChanges(existingProviderIDs: existingIDs)
            // Once a real mailbox snapshot succeeds, remove the illustrative
            // preview rows for this account so they cannot masquerade as live mail.
            messages.removeAll { $0.account == .iCloud && $0.providerMessageID == nil }
            messages = MailMessage.applyingHistoryDelta(
                existing: messages,
                changed: delta.changedMessages,
                removedProviderIDs: delta.removedMessageIDs,
                account: .iCloud
            )
            messages = MailMessage.applyingICloudFlags(existing: messages, flags: delta.messageFlags)
            let unreadCount = delta.messageFlags.filter(\.isUnread).count
            let flaggedCount = delta.messageFlags.filter(\.isFlagged).count
            iCloudSyncMessage = "iCloud updated · \(delta.changedMessages.count) new · \(delta.removedMessageIDs.count) removed · \(unreadCount) unread · \(flaggedCount) flagged"
        } catch {
            iCloudSyncMessage = "iCloud sync failed: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func refreshGmailInbox() async {
        guard let redirect = URL(string: gmailRedirectURI), redirect.scheme != nil else {
            gmailSyncMessage = "Gmail redirect URI is not configured"
            return
        }
        isGmailSyncing = true
        defer { isGmailSyncing = false }

        do {
            let configuration = GmailOAuthConfiguration(clientID: gmailClientID, redirectURI: redirect)
            let provider = GmailProvider(configuration: configuration)
            let existingGmail = messages.filter { $0.account == .gmail }

            if !gmailHistoryID.isEmpty {
                do {
                    let delta = try await provider.fetchHistoryChanges(since: gmailHistoryID)
                    // A successful provider delta means the demo rows for this
                    // account should no longer appear beside authenticated mail.
                    messages.removeAll { $0.account == .gmail && $0.providerMessageID == nil }
                    let updated = MailMessage.applyingHistoryDelta(
                        existing: messages,
                        changed: delta.changedMessages,
                        removedProviderIDs: delta.removedMessageIDs,
                        account: .gmail
                    )
                    messages = updated
                    gmailHistoryID = delta.historyID
                    gmailSyncMessage = "Gmail updated · \(delta.changedMessages.count) changed"
                    return
                } catch GmailAPIError.httpStatus(404) {
                    // Gmail has expired this history window. Fall through to a full snapshot.
                    gmailHistoryID = ""
                }
            }

            // First sync or expired history: establish a watermark, take a full
            // inbox snapshot, then replay changes that happened during that fetch.
            let profile = try await GmailAPIClient { try await GmailCredentialManager().validAccessToken(configuration: configuration) }.profile()
            let fetched = try await provider.fetchMessages()
            var reconciled = MailMessage.reconcilingProviderRefresh(
                existing: existingGmail,
                fetched: fetched,
                account: .gmail
            )
            if let startingHistoryID = profile.historyId {
                let catchUp = try await provider.fetchHistoryChanges(since: startingHistoryID)
                reconciled = MailMessage.applyingHistoryDelta(
                    existing: reconciled,
                    changed: catchUp.changedMessages,
                    removedProviderIDs: catchUp.removedMessageIDs,
                    account: .gmail
                ).filter { $0.account == .gmail }
                gmailHistoryID = catchUp.historyID
            }
            messages.removeAll { $0.account == .gmail }
            messages.append(contentsOf: reconciled)
            gmailSyncMessage = "Gmail full sync · \(reconciled.count) messages"
        } catch {
            if error as? MailProviderError == .authorizationRequired {
                gmailNeedsReauthorization = true
                gmailSyncMessage = "Gmail authorization expired · reconnect in account settings"
            } else {
                gmailSyncMessage = "Gmail sync failed: \(error.localizedDescription)"
            }
        }
    }

    private func loadSwipeConfigurations() {
        guard let data = swipeConfigurationJSON.data(using: .utf8),
              let stored = try? JSONDecoder().decode([String: MailSwipeConfiguration].self, from: data) else { return }
        var restored: [MailAccount: MailSwipeConfiguration] = [:]
        for account in MailAccount.allCases {
            restored[account] = stored[account.rawValue] ?? .standard
        }
        swipeConfigurations = restored
    }

    private func loadAccountIdentities() {
        guard let data = accountIdentityJSON.data(using: .utf8),
              let stored = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        accountIdentities = Dictionary(uniqueKeysWithValues: MailAccount.allCases.compactMap { account in
            stored[account.rawValue].map { (account, $0) }
        })
    }

    private func saveAccountIdentities(_ identities: [MailAccount: String]) {
        let stored = Dictionary(uniqueKeysWithValues: identities.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONEncoder().encode(stored),
              let encoded = String(data: data, encoding: .utf8) else { return }
        accountIdentityJSON = encoded
    }

    private func saveSwipeConfigurations(_ configurations: [MailAccount: MailSwipeConfiguration]) {
        let stored = Dictionary(uniqueKeysWithValues: configurations.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONEncoder().encode(stored),
              let encoded = String(data: data, encoding: .utf8) else { return }
        swipeConfigurationJSON = encoded
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(MailyPalette.slate)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Inbox")
                        .font(.system(size: 34, weight: .bold, design: .serif))
                        .tracking(-1.1)
                        .foregroundStyle(MailyPalette.ink)
                    if unreadMessageCount > 0 {
                        Text("\(unreadMessageCount) unread")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(MailyPalette.cobalt)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(MailyPalette.cobalt.opacity(0.08), in: Capsule())
                            .accessibilityLabel("\(unreadMessageCount) unread messages")
                    }
                }
            }
            Spacer()
            Button {
                withAnimation {
                    isSearchPresented.toggle()
                    if !isSearchPresented { searchQuery = "" }
                }
            } label: {
                Image(systemName: isSearchPresented ? "xmark" : "magnifyingglass")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(MailyPalette.ink)
                    .frame(width: 42, height: 42)
            }
            .accessibilityLabel(isSearchPresented ? "Close search" : "Search messages")
            Button { isComposePresented = true } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(MailyPalette.cobalt)
                    .frame(width: 42, height: 42)
            }
            .accessibilityLabel("Compose message")
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 17)
        .background(MailyPalette.paper)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(MailyPalette.slate)
            TextField("Search sender, subject or message", text: $searchQuery)
                .font(.system(size: 14))
                .foregroundStyle(MailyPalette.ink)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(MailyPalette.slate)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(MailyPalette.porcelain, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(MailyPalette.rule, lineWidth: 0.8)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
        .background(MailyPalette.paper)
    }

    private var emptySearchState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 25, weight: .light))
                .foregroundStyle(MailyPalette.slate)
            Text("No messages found")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(MailyPalette.ink)
            Text("Try another sender, subject or keyword.")
                .font(.system(size: 12))
                .foregroundStyle(MailyPalette.slate)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
    }

    private var accountPicker: some View {
        HStack(spacing: 8) {
            ForEach(InboxScope.allCases) { scope in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedScope = scope
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(scope.title)
                        Text("\(messageCount(for: scope))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(selectedScope == scope ? MailyPalette.porcelain.opacity(0.72) : MailyPalette.slate)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selectedScope == scope ? MailyPalette.porcelain : MailyPalette.ink)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                        .background(selectedScope == scope ? MailyPalette.ink : Color.clear, in: Capsule())
                        .overlay {
                            Capsule().stroke(selectedScope == scope ? Color.clear : MailyPalette.rule, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
        .background(MailyPalette.paper)
    }

    private func sectionHeader(messageCount: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("RECENT")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(MailyPalette.slate)
            Spacer()
            Text("\(messageCount) MESSAGES")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(1)
                .foregroundStyle(MailyPalette.slate)
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .background(MailyPalette.porcelain)
    }

    private var bottomNavigation: some View {
        HStack(spacing: 0) {
            navigationButton("tray.full.fill", title: "Inbox", selected: true) {}
            Spacer(minLength: 8)
            navigationButton("doc.text", title: "Drafts") { isDraftsPresented = true }
            Spacer(minLength: 8)
            navigationButton("clock", title: "Later", badge: snoozedMessages.count) { isLaterPresented = true }
            Spacer(minLength: 8)
            navigationButton(isSearchPresented ? "xmark" : "magnifyingglass", title: "Search") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isSearchPresented.toggle()
                    if !isSearchPresented { searchQuery = "" }
                }
            }
            Spacer(minLength: 8)
            navigationButton("slider.horizontal.3", title: "Settings") { isAccountSettingsPresented = true }
        }
        .padding(.horizontal, 30)
        .padding(.top, 11)
        .padding(.bottom, 10)
        .background(MailyPalette.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(MailyPalette.rule).frame(height: 0.5)
        }
    }

    private func navigationButton(
        _ symbol: String,
        title: String,
        selected: Bool = false,
        badge: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: selected ? .semibold : .regular))
                    if badge > 0 {
                        Circle()
                            .fill(MailyPalette.vermilion)
                            .frame(width: 6, height: 6)
                            .offset(x: 5, y: -3)
                    }
                }
                Text(title)
                    .font(.system(size: 9, weight: selected ? .bold : .medium))
            }
            .foregroundStyle(selected ? MailyPalette.cobalt : MailyPalette.slate)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func navigationItem(_ symbol: String, title: String, selected: Bool = false) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: selected ? .semibold : .regular))
            Text(title)
                .font(.system(size: 9, weight: selected ? .bold : .medium))
        }
        .foregroundStyle(selected ? MailyPalette.cobalt : MailyPalette.slate)
        .frame(minWidth: 38)
    }

    private func openConversation(_ conversation: MailConversation) {
        // Opening a thread marks every message in that provider thread as read,
        // both locally and in the connected mailbox.
        let unreadProviderMessages = conversation.messages.filter {
            $0.isUnread && $0.providerMessageID != nil
        }
        messages = MailConversation.markingAllAsRead(
            in: messages,
            account: conversation.account,
            threadID: conversation.threadID
        )
        let updatedMessages = messages.filter {
            $0.account == conversation.account && $0.threadID == conversation.threadID
        }
        selectedConversation = MailConversation(messages: updatedMessages)

        for message in unreadProviderMessages {
            Task { @MainActor in await markProviderMessageAsRead(message) }
        }
    }

    private func open(_ message: MailMessage) {
        if message.isUnread, message.providerMessageID != nil {
            Task { @MainActor in await markProviderMessageAsRead(message) }
        }
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            messages[index].isUnread = false
        }
        selectedMessage = message
    }

    @MainActor
    private func markProviderMessageAsRead(_ message: MailMessage) async {
        guard message.isUnread, message.providerMessageID != nil else { return }
        do {
            switch message.account {
            case .gmail:
                guard !gmailClientID.isEmpty,
                      let redirect = URL(string: gmailRedirectURI),
                      redirect.scheme != nil else {
                    gmailSyncMessage = "Gmail OAuth settings are incomplete"
                    return
                }
                let configuration = GmailOAuthConfiguration(clientID: gmailClientID, redirectURI: redirect)
                try await GmailProvider(configuration: configuration).perform(.toggleRead, on: message)
                gmailSyncMessage = "Gmail read status updated"
            case .iCloud:
                guard let email = accountIdentities[.iCloud],
                      email.caseInsensitiveCompare(iCloudCredentialEmail) == .orderedSame,
                      let configuration = try? ICloudMailConfiguration(emailAddress: email) else {
                    iCloudSyncMessage = "Reconnect iCloud Mail in account settings"
                    return
                }
                try await ICloudProvider(configuration: configuration).perform(.toggleRead, on: message)
                iCloudSyncMessage = "iCloud read status updated"
            }
        } catch {
            let detail = error.localizedDescription
            switch message.account {
            case .gmail:
                if error as? MailProviderError == .authorizationRequired {
                    gmailNeedsReauthorization = true
                    gmailSyncMessage = "Gmail authorization expired · reconnect in account settings"
                } else {
                    gmailSyncMessage = "Could not mark Gmail message as read: \\(detail)"
                }
            case .iCloud: iCloudSyncMessage = "Could not mark iCloud message as read: \\(detail)"
            }
        }
    }

    private func handle(_ action: MailSwipeAction, for message: MailMessage) {
        guard messages.contains(where: { $0.id == message.id }) else { return }
        // Snoozing is a local mailbox workflow for both providers. Handle it
        // before provider-specific remote actions so iCloud and Gmail behave alike.
        if action == .snooze {
            snoozeMessage(message)
            return
        }
        if message.account == .gmail, message.providerMessageID != nil {
            guard let redirect = URL(string: gmailRedirectURI), redirect.scheme != nil, !gmailClientID.isEmpty else {
                gmailSyncMessage = "Gmail OAuth settings are incomplete"
                return
            }
            Task { @MainActor in
                do {
                    let configuration = GmailOAuthConfiguration(clientID: gmailClientID, redirectURI: redirect)
                    try await GmailProvider(configuration: configuration).perform(action, on: message)
                    applyLocalAction(action, to: message, allowsUndo: false)
                    gmailSyncMessage = "Gmail action completed"
                } catch {
                    gmailSyncMessage = "Gmail action failed: \\(error.localizedDescription)"
                }
            }
            return
        }
        if message.account == .iCloud, message.providerMessageID != nil, (action == .toggleRead || action == .star || action == .archive || action == .delete) {
            guard let email = accountIdentities[.iCloud], let configuration = try? ICloudMailConfiguration(emailAddress: email) else {
                iCloudSyncMessage = "Set your iCloud email in account settings first"
                return
            }
            Task { @MainActor in
                do {
                    try await ICloudProvider(configuration: configuration).perform(action, on: message)
                    applyLocalAction(action, to: message, allowsUndo: false)
                    iCloudSyncMessage = action == .toggleRead ? "iCloud read status updated" : action == .star ? "iCloud flag updated" : action == .archive ? "iCloud message archived" : "iCloud message moved to Trash"
                } catch {
                    iCloudSyncMessage = "iCloud action failed: \\(error.localizedDescription)"
                }
            }
            return
        }
        applyLocalAction(action, to: message)
    }

    private func applyLocalAction(_ action: MailSwipeAction, to message: MailMessage, allowsUndo: Bool = true) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        if !allowsUndo {
            undoMessage = nil
            undoIndex = nil
        }
        switch action {
        case .archive, .delete:
            if allowsUndo {
                undoMessage = message
                undoIndex = index
                switch action {
                case .archive: undoTitle = "Moved to Archive"
                case .delete: undoTitle = "Moved to Trash"
                case .snooze: undoTitle = "Moved to Later"
                default: break
                }
            }
            messages.remove(at: index)
        case .toggleRead:
            messages[index].isUnread.toggle()
        case .star:
            messages[index].isFlagged.toggle()
        case .markImportant:
            messages[index].isImportant.toggle()
        case .snooze:
            break
        }
    }

    private func snoozeMessage(_ message: MailMessage) {
        let calendar = Calendar.current
        let todayAtNine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
        let wakeAt = todayAtNine > Date()
            ? todayAtNine
            : (calendar.date(byAdding: .day, value: 1, to: todayAtNine) ?? Date().addingTimeInterval(86_400))
        snoozeMessage(message, until: wakeAt)
    }

    private func snoozeMessage(_ message: MailMessage, until wakeAt: Date) {
        guard wakeAt > Date(),
              let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        let item = SnoozedMail(message: message, wakeAt: wakeAt)
        snoozedMessages.removeAll { $0.id == message.id }
        snoozedMessages.append(item)
        scheduleSnoozeNotification(for: item)
        messages.remove(at: index)
    }

    private func restoreSnoozedMessage(_ item: SnoozedMail) {
        cancelSnoozeNotification(for: item)
        snoozedMessages.removeAll { $0.id == item.id }
        if !messages.contains(where: { $0.id == item.id }) {
            messages.append(item.message)
        }
    }

    private func rescheduleSnoozedMessage(_ item: SnoozedMail, to wakeAt: Date) {
        guard let index = snoozedMessages.firstIndex(where: { $0.id == item.id }) else { return }
        let updated = SnoozedMail(message: item.message, wakeAt: wakeAt)
        snoozedMessages[index] = updated
        scheduleSnoozeNotification(for: updated)
    }

    private func wakeDueSnoozedMessages() {
        let now = Date()
        let due = snoozedMessages.filter { $0.wakeAt <= now }
        guard !due.isEmpty else { return }
        for item in due {
            cancelSnoozeNotification(for: item)
            if !messages.contains(where: { $0.id == item.id }) {
                messages.append(item.message)
            }
        }
        let dueIDs = Set(due.map(\.id))
        snoozedMessages.removeAll { dueIDs.contains($0.id) }
    }

    /// Requests notification permission only after the user explicitly snoozes a message.
    /// Snoozing itself remains available if permission is denied.
    private func scheduleSnoozeNotification(for item: SnoozedMail) {
        let center = UNUserNotificationCenter.current()
        Task {
            let settings = await center.notificationSettings()
            let status = settings.authorizationStatus
            let isAuthorized: Bool
            if status == .notDetermined {
                isAuthorized = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            } else {
                isAuthorized = status == .authorized || status == .provisional
            }
            guard isAuthorized, item.wakeAt > Date() else { return }

            let content = UNMutableNotificationContent()
            content.title = "Maily · Ready to return"
            content.subtitle = item.message.sender
            content.body = item.message.subject.isEmpty ? item.message.preview : item.message.subject
            content.sound = .default

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: item.wakeAt
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: snoozeNotificationIdentifier(for: item),
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    private func cancelSnoozeNotification(for item: SnoozedMail) {
        let identifier = snoozeNotificationIdentifier(for: item)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    private func snoozeNotificationIdentifier(for item: SnoozedMail) -> String {
        "maily.snooze.\(item.id.uuidString)"
    }

    private func loadSnoozedMessages() {
        guard !snoozedMessagesJSON.isEmpty,
              let data = snoozedMessagesJSON.data(using: .utf8),
              let stored = try? JSONDecoder().decode([SnoozedMail].self, from: data) else { return }
        snoozedMessages = stored
    }

    private func saveSnoozedMessages(_ items: [SnoozedMail]) {
        guard let data = try? JSONEncoder().encode(items),
              let encoded = String(data: data, encoding: .utf8) else { return }
        snoozedMessagesJSON = encoded
    }

    private func restoreLastMessage() {
        guard let message = undoMessage else { return }
        let insertionIndex = min(undoIndex ?? messages.count, messages.count)
        messages.insert(message, at: insertionIndex)
        undoMessage = nil
        undoIndex = nil
    }

    private static let previewMessages: [MailMessage] = [
        MailMessage(threadID: "apple-receipt-2026", sender: "Apple", subject: "Your receipt is ready", preview: "Thank you for your recent purchase. Your receipt is attached…", timeLabel: "09:42", account: .iCloud, initials: "A", isUnread: true, isImportant: true, category: "Receipt"),
        MailMessage(threadID: "apple-receipt-2026", sender: "Apple", subject: "Re: Your receipt is ready", preview: "Here is the updated receipt for your order…", timeLabel: "Yesterday", account: .iCloud, initials: "A", isUnread: false, category: "Receipt"),
        MailMessage(sender: "IKEA Family", subject: "A little inspiration for home", preview: "Discover this month's ideas and new arrivals…", timeLabel: "08:16", account: .gmail, initials: "I", isUnread: true, category: "Newsletter"),
        MailMessage(sender: "Anders Svensson", subject: "About next week", preview: "I wanted to check whether Tuesday still works for you…", timeLabel: "Yesterday", account: .iCloud, initials: "AS", isUnread: false, isFlagged: true, isVIP: true, needsReply: true, category: "Personal"),
        MailMessage(sender: "Netflix", subject: "New this week", preview: "A few new stories picked for your watchlist…", timeLabel: "Yesterday", account: .gmail, initials: "N", isUnread: true, category: "Updates"),
        MailMessage(sender: "Klarna", subject: "Your monthly summary", preview: "Your latest payment overview is ready to view…", timeLabel: "Fri", account: .gmail, initials: "K", isUnread: false, isImportant: true, isToDo: true, category: "Finance")
    ]
}

#Preview {
    InboxView()
}
