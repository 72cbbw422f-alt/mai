# Maily — Product roadmap

## Phase 0 — Foundation
- [x] Confirm product name: Maily
- [x] Confirm Swiss Editorial design direction
- [x] Define light-first brand palette and typography rules
- [x] Define inbox and account identity principles
- [x] Define swipe actions: Archive / Delete / Read-Unread / Snooze
- [x] Create initial app mark and wordmark source assets
- [ ] Establish native iOS project structure and build configuration

## Phase 1 — Core mail client
- [ ] Account onboarding and secure credential storage
- [ ] iCloud and Gmail account support
- [ ] Unified inbox and per-account inboxes
- [ ] Message list, detail and threaded conversations
- [ ] Compose, reply, reply-all and forward
- [ ] Search, folders and provider synchronization
- [ ] Swipe actions with undo and per-account customization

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
