import SwiftUI

/// Lets the user tune the four swipe slots independently for iCloud and Gmail.
public struct SwipeSettingsView: View {
    @Binding public var configurations: [MailAccount: MailSwipeConfiguration]
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAccount: MailAccount = .iCloud

    public init(configurations: Binding<[MailAccount: MailSwipeConfiguration]>) {
        self._configurations = configurations
    }

    private var currentConfiguration: MailSwipeConfiguration {
        configurations[selectedAccount] ?? .standard
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Account", selection: $selectedAccount) {
                        ForEach(MailAccount.allCases) { account in
                            Text(account.title).tag(account)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Mailbox")
                }

                Section {
                    actionPicker(
                        title: "Short swipe",
                        detail: "A quick gesture",
                        selection: configurationBinding(\.leftShort)
                    )
                    actionPicker(
                        title: "Long swipe",
                        detail: "A deliberate full swipe",
                        selection: configurationBinding(\.leftLong)
                    )
                } header: {
                    Label("Swipe left", systemImage: "arrow.left")
                } footer: {
                    Text("Short and long swipes have separate activation distances. Delete should remain a deliberate action.")
                }

                Section {
                    actionPicker(
                        title: "Short swipe",
                        detail: "A quick gesture",
                        selection: configurationBinding(\.rightShort)
                    )
                    actionPicker(
                        title: "Long swipe",
                        detail: "A deliberate full swipe",
                        selection: configurationBinding(\.rightLong)
                    )
                } header: {
                    Label("Swipe right", systemImage: "arrow.right")
                }

                Section {
                    Button("Restore defaults") {
                        configurations[selectedAccount] = .standard
                    }
                    .foregroundStyle(MailyPalette.cobalt)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MailyPalette.paper)
            .navigationTitle("Swipe actions")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(MailyPalette.cobalt)
                }
            }
        }
        .tint(MailyPalette.cobalt)
    }

    private func configurationBinding(
        _ keyPath: WritableKeyPath<MailSwipeConfiguration, MailSwipeAction>
    ) -> Binding<MailSwipeAction> {
        Binding(
            get: { currentConfiguration[keyPath: keyPath] },
            set: { newValue in
                var updated = currentConfiguration
                updated[keyPath: keyPath] = newValue
                configurations[selectedAccount] = updated
            }
        )
    }

    private func actionPicker(
        title: String,
        detail: String,
        selection: Binding<MailSwipeAction>
    ) -> some View {
        Picker(selection: selection) {
            ForEach(MailSwipeAction.allCases) { action in
                Label(action.title, systemImage: action.symbol)
                    .tag(action)
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(MailyPalette.slate)
            }
        }
    }
}
