import SwiftUI

/// Local mailbox identity settings used to prepare accurate reply-all recipient lists.
public struct MailAccountSettingsView: View {
    @Binding public var identities: [MailAccount: String]
    @Binding public var swipeConfigurations: [MailAccount: MailSwipeConfiguration]
    @Environment(\.dismiss) private var dismiss
    private let onGmailConnected: (String) -> Void
    private let onGmailDisconnected: () -> Void

    public init(
        identities: Binding<[MailAccount: String]>,
        swipeConfigurations: Binding<[MailAccount: MailSwipeConfiguration]>,
        onGmailConnected: @escaping (String) -> Void = { _ in },
        onGmailDisconnected: @escaping () -> Void = {}
    ) {
        self._identities = identities
        self._swipeConfigurations = swipeConfigurations
        self.onGmailConnected = onGmailConnected
        self.onGmailDisconnected = onGmailDisconnected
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
                    Text("Used to identify your own address in Reply all. The iCloud address is a local setting; Gmail can be connected separately below.")
                }

                #if os(iOS)
                Section {
                    ICloudConnectionSettingsView(
                        emailAddress: Binding(
                            get: { identities[.iCloud] ?? "" },
                            set: { value in
                                let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                                if cleaned.isEmpty {
                                    identities.removeValue(forKey: .iCloud)
                                } else {
                                    identities[.iCloud] = cleaned
                                }
                            }
                        )
                    )
                } header: {
                    Text("iCloud Mail connection")
                }

                Section {
                    GmailConnectionSettingsView(
                        onConnected: { email in
                            identities[.gmail] = email
                            onGmailConnected(email)
                        },
                        onDisconnected: {
                            identities.removeValue(forKey: .gmail)
                            onGmailDisconnected()
                        }
                    )
                } header: {
                    Text("Gmail connection")
                }
                #endif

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
            HStack(alignment: .center) {
                Text(account.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MailyPalette.ink)
                Spacer()
                Label(account == .gmail ? "Gmail status below" : "Manual identity", systemImage: "circle.dashed")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MailyPalette.slate)
            }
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

            if let address = identities[account], !address.isEmpty {
                if MailAddress.isValidEmailAddress(address) {
                    Label("Reply identity saved on this device", systemImage: "checkmark.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MailyPalette.sage)
                } else {
                    Label("Enter a valid email address", systemImage: "exclamationmark.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MailyPalette.vermilion)
                }
            } else {
                Text("No reply identity configured")
                    .font(.system(size: 11))
                    .foregroundStyle(MailyPalette.slate)
            }
        }
        .padding(.vertical, 4)
    }
}
