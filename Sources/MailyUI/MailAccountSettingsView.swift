import SwiftUI

/// Local mailbox identity settings used to prepare accurate reply-all recipient lists.
public struct MailAccountSettingsView: View {
    @Binding public var identities: [MailAccount: String]
    @Binding public var swipeConfigurations: [MailAccount: MailSwipeConfiguration]
    @Environment(\\.dismiss) private var dismiss

    public init(
        identities: Binding<[MailAccount: String]>,
        swipeConfigurations: Binding<[MailAccount: MailSwipeConfiguration]>
    ) {
        self._identities = identities
        self._swipeConfigurations = swipeConfigurations
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    accountField(.iCloud, placeholder: "name@icloud.com")
                    accountField(.gmail, placeholder: "name@gmail.com")
                } header: {
                    Text("Your email addresses")
                } footer: {
                    Text("Used to identify your own address in Reply all. These are local settings only; they do not connect or authenticate an account.")
                }

                Section {
                    NavigationLink {
                        SwipeSettingsView(configurations: $swipeConfigurations)
                    } label: {
                        Label("Swipe actions", systemImage: "hand.draw")
                    }
                } footer: {
                    Text("Configure short and long swipe gestures separately for iCloud and Gmail.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(MailyPalette.paper)
            .navigationTitle("Mail accounts")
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

    private func accountField(_ account: MailAccount, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(account.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(MailyPalette.ink)
            TextField(placeholder, text: Binding(
                get: { identities[account] ?? "" },
                set: { value in
                    let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if cleaned.isEmpty {
                        identities.removeValue(forKey: account)
                    } else {
                        identities[account] = cleaned
                    }
                }
            ))
            .font(.system(size: 15))
            .autocorrectionDisabled()

            if let address = identities[account], !address.isEmpty,
               !MailAddress.isValidEmailAddress(address) {
                Label("Enter a valid email address", systemImage: "exclamationmark.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MailyPalette.vermilion)
            }
        }
        .padding(.vertical, 4)
    }
}
