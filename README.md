# Maily

A distinctive, light-first email client for iPhone, designed around the **Swiss Editorial** visual language and the approved blue folded-envelope symbol.

## Product direction

Maily brings together multiple email accounts with a clean, editorial inbox, verified sender identities, richer message statuses and fast gesture-driven actions.

### Design
- Swiss Editorial: disciplined typography, strong grid, deliberate whitespace and confident color.
- Light-first palette: warm paper, porcelain, ink, cobalt and sky blue.
- Brand symbol: the simple blue envelope with a pale-cyan folded flap on an aqua-to-ivory background.
- Native SwiftUI interface, iPhone first.

### Signature swipe gestures

| Direction | Short swipe | Long swipe |
|---|---|---|
| Left | Archive | Delete (move to Trash) |
| Right | Read / Unread | Snooze |

All actions will be customizable per account. Destructive actions must be deliberate and undoable.

## Repository map

- `Assets/Brand/` — app icon and wordmark vector sources.
- `docs/DESIGN_SYSTEM.md` — visual rules, color tokens, interaction and accessibility.
- `docs/ROADMAP.md` — implementation phases and technical guardrails.
- `Sources/MailyUI/` — reusable SwiftUI interface library.
- `Sources/MailyApp/` — iOS application entry point.
- `Tests/MailyUITests/` — model and account-scope tests.
- `project.yml` — XcodeGen project definition.

## Current implementation

- Light-first Swiss Editorial inbox with iCloud/Gmail account filters.
- Live local search across sender, subject, preview and category.
- Configurable short and long swipe actions for each account, including archive, delete, read/unread, snooze, flag and important.
- Undo affordance for local preview removals.
- Tap-to-open message detail sheet and newsletter unsubscribe preview.
- Compose screen with explicit iCloud/Gmail sender-account selection and provider-backed send actions.
- iCloud IMAP inbox synchronization and SMTP delivery use a Keychain-stored app-specific password; real authenticated mailbox behavior still needs live-account verification.
- Independent VIP, needs-reply, waiting-for-reply and to-do status indicators.
- Per-account swipe settings screen, connected to inbox gestures and saved locally between launches.
- Swift Package tests and an iOS Simulator CI build workflow have been added.

## Important limitation

The inbox starts with clearly identifiable sample messages for preview. After a successful provider sync, sample rows for that account are removed so they are not mixed with live mail. Gmail and iCloud support selected provider-backed operations; capabilities differ by provider. iCloud SMTP is connected to compose, but a successful live authenticated send has not yet been verified. Snooze and unsubscribe are not provider-backed.
