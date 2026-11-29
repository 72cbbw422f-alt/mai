# Maily

A distinctive, light-first email client for iPhone, designed around the **Swiss Editorial** visual language.

## Product direction

Maily brings together multiple email accounts with a clean, editorial inbox, verified sender identities, richer message statuses and fast gesture-driven actions.

### Design
- Swiss Editorial: disciplined typography, strong grid, deliberate whitespace and confident color.
- Light-first palette: warm paper, porcelain, ink, cobalt and restrained vermilion.
- Lowercase wordmark: **maily**.
- Brand symbol: a folded geometric envelope, not a letter monogram.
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
- `Sources/MailyUI/` — reusable SwiftUI foundation.

## Current status

The initial design foundation and first reusable inbox components are being established on the `design/swiss-editorial-foundation` branch. Provider integration, authentication and live synchronization are later implementation phases; no real mailbox connection is implied by the preview inbox.
