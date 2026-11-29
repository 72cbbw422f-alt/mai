import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct SwipeableMessageRow: View {
    public let message: MailMessage
    public let onAction: (MailSwipeAction) -> Void
    public let onOpen: () -> Void

    @State private var horizontalOffset: CGFloat = 0

    public init(
        message: MailMessage,
        onAction: @escaping (MailSwipeAction) -> Void,
        onOpen: @escaping () -> Void = {}
    ) {
        self.message = message
        self.onAction = onAction
        self.onOpen = onOpen
    }

    private var revealedAction: (title: String, symbol: String, tint: Color)? {
        if horizontalOffset < -150 {
            return ("Delete", "trash", MailyPalette.vermilion)
        }
        if horizontalOffset < -42 {
            return ("Archive", "archivebox", Color(red: 0.20, green: 0.43, blue: 0.31))
        }
        if horizontalOffset > 150 {
            return ("Snooze", "clock", Color(red: 0.43, green: 0.32, blue: 0.57))
        }
        if horizontalOffset > 42 {
            return (message.isUnread ? "Mark read" : "Mark unread", "envelope.open", MailyPalette.cobalt)
        }
        return nil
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
                    let distance = value.translation.width
                    let action: MailSwipeAction?
                    if distance <= -150 {
                        action = .delete
                    } else if distance <= -52 {
                        action = .archive
                    } else if distance >= 150 {
                        action = .snooze
                    } else if distance >= 52 {
                        action = .toggleRead
                    } else {
                        action = nil
                    }

                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        horizontalOffset = 0
                    }
                    if let action {
                        #if canImport(UIKit)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        #endif
                        onAction(action)
                    }
                }
        )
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

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(message.sender)
                        .font(.system(size: 15, weight: message.isUnread ? .bold : .medium))
                        .foregroundStyle(MailyPalette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(message.timeLabel)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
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
                    if message.isUnread {
                        Circle()
                            .fill(MailyPalette.cobalt)
                            .frame(width: 6, height: 6)
                            .accessibilityLabel("Unread")
                    }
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
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(MailyPalette.rule)
                .frame(height: 0.5)
                .padding(.leading, 73)
        }
    }
}
