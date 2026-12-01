# Maily — Product roadmap

## Phase 0 — Foundation
- [x] Confirm product name: Maily
- [x] Confirm Swiss Editorial design direction
- [x] Define light-first brand palette and typography rules
- [x] Approve blue folded-envelope app symbol
- [x] Define inbox and account identity principles
- [x] Define swipe actions: Archive / Delete / Read-Unread / Snooze
- [x] Add SwiftUI package and native iOS app entry point
- [x] Add XcodeGen project definition
- [x] Add initial package tests and iOS Simulator CI workflow

## Phase 1 — Core mail client
- [x] Unified and per-account inbox preview
- [x] Message row with sender, subject, preview and status indicators
- [x] Local preview swipe actions and undo affordance
- [x] Message detail view foundation
- [x] Live local search across sender, subject, preview and category
- [x] Dynamic locale-aware inbox date header
- [x] Native compose-screen foundation with explicit account selection
- [x] Independent VIP, needs-reply, waiting and to-do status fields
- [x] Status indicators in inbox rows and message detail
- [x] Account connection settings and secure Keychain credential storage
- [x] Initial iCloud and Gmail provider authentication and mailbox adapters (live-account verification remains)
- [ ] Live unified inbox and per-account inboxes
- [x] Safe conversation grouping model using provider thread IDs, scoped per account\n- [x] Grouped conversation rows with message and unread counts in inbox preview\n- [x] Expandable per-message cards in the conversation reader\n- [ ] Provider timestamp ordering and full MIME message rendering
- [x] Local reply and reply-all draft flow from a conversation\n- [x] New-message send flow connected to Gmail and iCloud provider adapters
- [ ] Provider-backed draft persistence, reply, reply-all and forward
- [ ] Verify authenticated iCloud SMTP delivery with a real mailbox
- [ ] Search, folders and provider synchronization
- [x] Per-account configurable short and long swipe actions in the local preview
- [x] Persist per-account swipe preferences locally between app launches
- [ ] Provider-backed swipe actions with undo and provider synchronization

## Phase 2 — Identity and workflow
- [ ] Verified sender/company logos with safe fallback
- [ ] Independent message statuses and workflow labels
- [ ] VIP senders and focused inbox sections
- [ ] Snooze and scheduled send
- [ ] Newsletter identification and safe unsubscribe flow
- [ ] Attachment preview and handling

## Phase 3 — Intelligence and polish
- [ ] Smart categories and summaries
- [ ] Follow-up reminders and waiting-for-reply view
- [ ] Push notifications and background refresh
- [ ] iPad adaptive layout
- [ ] Dark theme
- [ ] Accessibility, performance and sync reliability testing

## Technical guardrails
- Provider-native state and Maily-specific workflow metadata must remain distinct.
- Use OAuth for Gmail and the appropriate secure account flow for iCloud; never store raw passwords in app preferences.
- Use secure storage for tokens and credentials.
- Do not claim unsubscribe, send, delete or sync success until the provider confirms it.
- Treat swipe delete as move-to-trash, with undo; permanent deletion is a separate explicit action.
- Preview interactions must be labeled honestly and must not imply a real mailbox is connected.
