import SwiftUI

/// A focused list of messages the user has asked Maily to bring back later.
public struct LaterView: View {
    public let messages: [SnoozedMail]
    public let onRestore: (SnoozedMail) -> Void
    public let onReschedule: (SnoozedMail, Date) -> Void
    public let onClose: () -> Void

    public init(
        messages: [SnoozedMail],
        onRestore: @escaping (SnoozedMail) -> Void,
        onReschedule: @escaping (SnoozedMail, Date) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.messages = messages.sorted { $0.wakeAt < $1.wakeAt }
        self.onRestore = onRestore
        self.onReschedule = onReschedule
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            Group {
                if messages.isEmpty {
                    emptyState
                } else {
                    List(messages) { item in
                        messageRow(item)
                            .listRowInsets(EdgeInsets(top: 12, leading: 20, bottom: 12, trailing: 20))
                            .listRowSeparatorTint(MailyPalette.rule)
                            .listRowBackground(MailyPalette.porcelain)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(MailyPalette.porcelain)
                }
            }
            .navigationTitle("Later")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("Done", action: onClose)
                        .foregroundStyle(MailyPalette.cobalt)
                }
            }
            .background(MailyPalette.porcelain)
        }
        .tint(MailyPalette.cobalt)
        .preferredColorScheme(.light)
    }

    private func messageRow(_ item: SnoozedMail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.message.sender)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                    .lineLimit(1)
                Spacer()
                Text(item.wakeAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(MailyPalette.slate)
            }
            Text(item.message.subject)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(MailyPalette.ink)
                .lineLimit(1)
            Text(item.message.preview)
                .font(.system(size: 12))
                .foregroundStyle(MailyPalette.slate)
                .lineLimit(2)
            HStack {
                Label(item.message.account.title, systemImage: "envelope")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
                Spacer()
                Menu {
                    Button("Later today · 17:00", systemImage: "sun.max") {
                        onReschedule(item, Self.todayAt(hour: 17))
                    }
                    Button("Tomorrow · 09:00", systemImage: "sunrise") {
                        onReschedule(item, Self.dayAt(hour: 9, offset: 1))
                    }
                    Button("This weekend · 09:00", systemImage: "calendar") {
                        onReschedule(item, Self.nextSaturdayAtNine())
                    }
                    Button("Next week · 09:00", systemImage: "calendar.badge.clock") {
                        onReschedule(item, Self.nextMondayAtNine())
                    }
                    Divider()
                    Button("Return to inbox", systemImage: "arrow.uturn.backward") {
                        onRestore(item)
                    }
                } label: {
                    Label("Reschedule", systemImage: "clock.arrow.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 2)
    }

    private static func todayAt(hour: Int) -> Date {
        let calendar = Calendar.current
        let today = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return today > Date() ? today : dayAt(hour: 9, offset: 1)
    }

    private static func dayAt(hour: Int, offset: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: offset, to: Date()) ?? Date().addingTimeInterval(Double(offset) * 86_400)
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    private static func nextSaturdayAtNine() -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let daysUntilSaturday = (7 - weekday + 7) % 7
        let offset = daysUntilSaturday == 0 ? 7 : daysUntilSaturday
        let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }

    private static func nextMondayAtNine() -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let daysUntilMonday = (9 - weekday) % 7
        let offset = daysUntilMonday == 0 ? 7 : daysUntilMonday
        let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "clock")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(MailyPalette.slate)
            Text("Nothing waiting")
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .foregroundStyle(MailyPalette.ink)
            Text("Messages you snooze will appear here until it is time to bring them back.")
                .font(.system(size: 13))
                .foregroundStyle(MailyPalette.slate)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MailyPalette.porcelain)
    }
}
