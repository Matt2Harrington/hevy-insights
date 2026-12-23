import SwiftUI

/// Takes a personal Hevy API key. Closes itself once Hevy has accepted the key.
struct APIKeySheet: View {
    let status: HevyAccountStatus
    let problem: LocalizedStringResource?
    let connect: (String) -> Void

    @State private var key = ""
    @State private var hasTried = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Page {
                PageSection {
                    SecureField("API key", text: $key)
                        .text(.body)
                        .focused($isFocused)
                        .submitLabel(.go)
                        .onSubmit(submit)
                        .padding(14)
                        .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
                    if hasTried, status == .signedOut, let problem {
                        StatusLabel(status: .caution, text: problem)
                            .text(.detail)
                    }
                    Button(action: submit) {
                        Text("Connect")
                            .opacity(status == .connecting ? 0 : 1)
                            .overlay {
                                if status == .connecting { ProgressView().tint(.white) }
                            }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!canSubmit)
                    Note("Hevy Pro accounts can create a key on Hevy's developer site. Copy it there and paste it here.")
                    Link(destination: URL(string: "https://developers.hevy.com/api-key")!) {
                        Text("Get your key from Hevy")
                            .text(.body)
                            .foregroundStyle(Theme.accent)
                    }
                    Note("The key gives full access to your Hevy account. It is kept in this device's Keychain, sent only to Hevy, and deleted when you disconnect.")
                }
            }
            .navigationTitle("Hevy API Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlainToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Text("Cancel")
                            .text(.body)
                            .foregroundStyle(Theme.accent)
                            .fixedSize()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { isFocused = true }
        .onChange(of: status) { _, status in
            if case .signedIn = status { dismiss() }
        }
    }

    private var canSubmit: Bool {
        status != .connecting && !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submit() {
        guard canSubmit else { return }
        hasTried = true
        connect(key)
    }
}
