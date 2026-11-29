# Maily — Design system

**Product:** Maily  
**Platform:** iPhone first, iPad-aware architecture  
**Design direction:** Swiss Editorial  
**Status:** Initial visual foundation approved.

## Product character

Maily is a confident, editorial email client: precise, calm, tactile and unmistakably its own. It borrows the clarity of Swiss graphic design—strong typographic hierarchy, disciplined grids, deliberate whitespace and high-contrast color—without looking like a generic productivity dashboard or a clone of Apple Mail.

The interface is light-first. Dark mode is a considered alternate theme, not the identity of the product.

## Brand

- Wordmark: **maily**, lowercase.
- Primary symbol: a simple, bold blue envelope with a distinctive pale-cyan folded flap. The symbol is a pictogram, not a letterform.
- App icon background: a soft vertical wash from pale aqua to warm ivory.
- No red notification square, monogram, or extra decorative mark in the approved icon.
- Keep the envelope silhouette clean and legible at small sizes.

## Color tokens

| Token | Hex | Use |
|---|---|---|
| Paper | #F4F0E7 | Main canvas |
| Porcelain | #FBFAF7 | Raised surfaces and message rows |
| Ink | #17212B | Primary text |
| Slate | #68737D | Secondary text and metadata |
| Cobalt | #2677F2 | Primary actions and links |
| Sky | #65D5FF | Brand envelope flap |
| Aqua | #D6F8F3 | App icon background highlight |
| Vermilion | #D94B3D | Destructive actions, not the logo |
| Rule | #D9D6CE | Hairlines and separators |
| Sage | #DCE9DF | Positive/success state |
| Lilac | #E9E2F2 | Snoozed state |

The app icon uses its own aqua-to-ivory background. Do not apply the previous black-and-orange visual identity.

## Typography and layout

- Use the system San Francisco family for UI and message content.
- Use editorial scale and weight contrast rather than decorative typefaces.
- Section headings may use a restrained serif treatment if it remains native-feeling and highly legible.
- Use a disciplined 8-point spacing system.
- Prefer open layouts, hairline dividers and clear alignment over stacks of rounded cards.
- Message rows should feel like an editorial index: sender identity, subject, preview, account and status have distinct hierarchy.
- Use company logos only when the sender identity is confidently verified; otherwise use contact imagery or initials.

## Inbox structure

1. A clear account switcher for All Mail, iCloud and Gmail.
2. A compact, editorial section header.
3. Optional focused lanes: Important, Needs reply, Waiting, Newsletters and Receipts.
4. Message rows with sender mark, sender, subject, preview, timestamp, account identity and multiple status indicators.
5. A compose action that is easy to reach but does not dominate the layout.

Account identity must remain visible in both the inbox and the message detail view. Reply and compose flows must make the sending account explicit.

## Swipe interaction model

Default gestures are intentionally predictable and customizable per account:

| Direction | Gesture | Default action |
|---|---|---|
| Left | Short swipe | Archive |
| Left | Full/long swipe | Delete |
| Right | Short swipe | Toggle read/unread |
| Right | Full/long swipe | Snooze |

Interaction requirements:
- Reveal a clear action surface that tracks the user's finger.
- Show a distinct icon and label before the action commits.
- Use haptic feedback at the activation threshold.
- A long swipe must cross a deliberate threshold; a short swipe must never delete.
- Archive and delete should provide immediate undo.
- Delete maps to the provider's Trash/Deleted Items behavior, not permanent deletion.
- Snooze opens a concise time picker when no preset is configured.
- Support per-account customization and a reset-to-default option.
- Provide accessible alternatives through a message context menu and VoiceOver actions.
- Do not use diagonal gestures; they are difficult to discover and unreliable.

## Message statuses

Statuses are independent attributes, not mutually exclusive folders. A message may be unread, important and flagged simultaneously.

Initial status vocabulary:
- Unread / Read
- Important
- Flagged
- VIP sender
- To do
- Waiting for reply
- Snoozed
- Scheduled
- Archived

Provider-native flags and read state should sync where supported. App-specific workflow states must be stored separately and must not silently overwrite provider data.

## Unsubscribe experience

For eligible mailing-list messages, show a prominent but calm unsubscribe panel above the message body. Use RFC List-Unsubscribe and List-Unsubscribe-Post where available. Explain the method before using a fallback web link. Never expose the action on ordinary personal messages or claim success until the provider confirms the request.

## Accessibility and motion

- Meet Dynamic Type and VoiceOver expectations.
- Maintain strong text contrast on Paper and Porcelain.
- Never communicate status through color alone; pair color with iconography and labels.
- Respect Reduce Motion.
- Keep swipe actions available through accessible controls.

## Implementation principles

- Native SwiftUI, iPhone first.
- Separate provider synchronization from local workflow metadata.
- Build a reusable design-token layer before polishing individual screens.
- Keep provider-specific behavior behind account/provider abstractions.
- Treat logo verification, unsubscribe safety and destructive actions as correctness requirements, not decorative features.
