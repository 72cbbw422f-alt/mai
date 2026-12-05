import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct SwipeableMessageRow: View {
    public let message: MailMessage
    public let onAction: (MailSwipeAction) -> Void
    public let onOpen: () -> Void
    public let onSnooze: (Date) -> Void
    public let swipeConfiguration: MailSwipeConfiguration

    @State private var horizontalOffset: CGFloat = 0
    @State private var isSnoozeOptionsPresented = false

    public init(
        message: MailMessage,
        onAction: @escaping (MailSwipeAction) -> Void,
        onOpen: @escaping () -> Void = {},
        onSnooze: @escaping (Date) -> Void = { _ in },
        swipeConfiguration: MailSwipeConfiguration = .standard
    ) {
        self.message = message
        self.onAction = onAction
        self.onOpen = onOpen
        self.onSnooze = onSnooze
        self.swipeConfiguration = swipeConfiguration
    }

    private var revealedAction: (title: String, symbol: String, tint: Color)? {
        guard let action = swipeConfiguration.action(for: horizontalOffset) else { return nil }
        let title = action == .toggleRead
            ? (message.isUnread ? "Mark read" : "Mark unread")
            : action.title
        let tint: Color
        switch action {
        case .delete: tint = MailyPalette.vermilion
        case .archive: tint = MailyPalette.sage
        case .snooze: tint = MailyPalette.lilac
        case .toggleRead: tint = MailyPalette.cobalt
        case .star, .markImportant: tint = MailyPalette.cobalt
        }
        return (title, action.symbol, tint)
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if horizontalOffset > 0 {
                    Spacer(minLength: 0)
                    actionReveal
                } else {
                    actionReveal
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 18)

            messageContent
                .background(MailyPalette.porcelain)
                .offset(x: horizontalOffset)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard abs(horizontalOffset) < 8 else { return }
                    onOpen()
                }
        }
        .background(MailyPalette.paper)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    horizontalOffset = min(max(value.translation.width, -210), 210)
                }
                .onEnded { value in
                    let action = swipeConfiguration.action(for: value.translation.width)

                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        horizontalOffset = 0
                    }
                    if let action {
                        #if canImport(UIKit)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        #endif
                        if action == .snooze {
                            isSnoozeOptionsPresented = true
                        } else {
                            onAction(action)
                        }
                    }
                }
        )
        .confirmationDialog("Bring this message back", isPresented: $isSnoozeOptionsPresented, titleVisibility: .visible) {
            Button("Later today · 17:00") { onSnooze(dateTodayAt(hour: 17)) }
            Button("Tomorrow · 09:00") { onSnooze(dateAfterDays(1, hour: 9)) }
            Button("This weekend · Saturday 09:00") { onSnooze(nextSaturdayAtNine()) }
            Button("Next week · Monday 09:00") { onSnooze(nextMondayAtNine()) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose when this message should return to your inbox.")
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Tap to open. Swipe left to archive or delete. Swipe right to change read status or snooze.")
    }

    @ViewBuilder
    private var actionReveal: some View {
        if let action = revealedAction {
            VStack(spacing: 5) {
                Image(systemName: action.symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(action.title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.7)
            }
            .foregroundStyle(action.tint)
            .frame(width: 76)
            .transition(.opacity)
        }
    }


    private func dateTodayAt(hour: Int) -> Date {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
        return today > now ? today : dateAfterDays(1, hour: 9)
    }

    private func dateAfterDays(_ days: Int, hour: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: days, to: Date()) ?? Date()
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    private func nextSaturdayAtNine() -> Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: Date())
        let days = ((7 - weekday + 7) % 7)
        return dateAfterDays(days == 0 ? 7 : days, hour: 9)
    }

    private func nextMondayAtNine() -> Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: Date())
        let days = (9 - weekday + 7) % 7
        return dateAfterDays(days == 0 ? 7 : days, hour: 9)
    }

    private func statusMark(_ title: String, symbol: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .semibold))
            Text(title)
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }

    private var messageContent: some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack {
                Circle()
                    .fill(message.account == .iCloud ? Color(red: 0.88, green: 0.91, blue: 0.94) : Color(red: 0.91, green: 0.89, blue: 0.84))
                Text(message.initials)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(MailyPalette.ink)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if message.isUnread {
                        Circle().fill(MailyPalette.cobalt).frame(width: 6, height: 6).accessibilityLabel("Unread")
                    }
                    Text(message.sender)
                        .font(.system(size: 15, weight: message.isUnread ? .bold : .medium))
                        .foregroundStyle(MailyPalette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(message.timeLabel)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(MailyPalette.slate)
                }

                HStack(spacing: 6) {
                    Text(message.subject)
                        .font(.system(size: 13, weight: message.isUnread ? .semibold : .regular))
                        .foregroundStyle(MailyPalette.ink)
                        .lineLimit(1)
                    if message.isImportant {
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(MailyPalette.vermilion)
                    }
                    if message.isFlagged {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(MailyPalette.cobalt)
                    }
                }

                Text(message.preview)
                    .font(.system(size: 12))
                    .foregroundStyle(MailyPalette.slate)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(message.account.title)
                    Text("·")
                    Text(message.category)
                    if message.isVIP {
                        statusMark("VIP", symbol: "star.fill", color: MailyPalette.cobalt)
                    }
                    if message.needsReply {
                        statusMark("Reply", symbol: "arrowshape.turn.up.left.fill", color: MailyPalette.vermilion)
                    }
                    if message.isWaitingForReply {
                        statusMark("Waiting", symbol: "hourglass", color: MailyPalette.slate)
                    }
                    if message.isToDo {
                        statusMark("To do", symbol: "checkmark.circle", color: MailyPalette.slate)
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(MailyPalette.slate)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 17)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(MailyPalette.rule)
                .frame(height: 0.5)
                .padding(.leading, 73)
        }
    }
}
