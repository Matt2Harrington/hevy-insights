import SwiftUI

/// Where the numbers come from: the Hevy account, Apple Health, and demo data.
public struct InsightsConnectionsView: View {
    let model: InsightsModel

    public init(model: InsightsModel) {
        self.model = model
    }

    public var body: some View {
        @Bindable var model = model
        NavigationStack {
            Page {
                BalancedColumns {
                    HevySection(
                        status: model.hevy.status, methods: model.hevy.signInMethods, problem: model.hevy.lastError ?? model.syncError,
                        canDisconnect: model.hevy.canDisconnect, syncedAt: model.content?.syncedAt,
                        activity: model.activity,
                        connect: { Task { await model.connectHevy() } },
                        connectWithKey: { key in Task { await model.connectHevy(apiKey: key) } },
                        sync: { Task { await model.reload() } },
                        disconnect: { Task { await model.disconnectHevy() } }
                    )
                    HealthSection(
                        access: model.recovery.access, dayCount: max(model.healthDayCount, model.nutritionDayCount),
                        request: { Task { await model.requestHealthAccess() } }
                    )
                    DemoSection(isSignedIn: model.isSignedIn, prefersDemo: $model.prefersDemo)
                    PrivacySection()
                }
            }
            .navigationTitle("Sources")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// A source on one line, as Hevy lists an integration: its tile, its name over its state, and
/// the button that connects it.
private struct SourceRow<Action: View>: View {
    let title: LocalizedStringResource
    let symbol: String
    let status: LocalizedStringResource
    let isOn: Bool
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 48)
                .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .text(.body)
                StatusLabel(
                    status: StatusStyle(
                        symbol: isOn ? "checkmark.circle.fill" : "circle.dashed", tint: isOn ? Theme.good : Theme.label
                    ),
                    text: status
                )
                .text(.caption)
                .foregroundStyle(Theme.label)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            action
        }
    }
}

private struct HevySection: View {
    let status: HevyAccountStatus
    let methods: Set<HevySignInMethod>
    let problem: LocalizedStringResource?
    let canDisconnect: Bool
    let syncedAt: Date?
    let activity: InsightsModel.Activity
    let connect: () -> Void
    let connectWithKey: (String) -> Void
    let sync: () -> Void
    let disconnect: () -> Void

    @State private var isConfirmingDisconnect = false
    @State private var isEnteringKey = false

    var body: some View {
        PageSection {
            SourceRow(title: "Hevy", symbol: "dumbbell.fill", status: statusText, isOn: isSignedIn) {
                switch status {
                case .signedOut:
                    Button("Connect", action: methods.contains(.hevy) ? connect : { isEnteringKey = true })
                        .buttonStyle(PrimaryButtonStyle(fillsWidth: false))
                case .connecting:
                    ProgressView()
                case .unavailable, .signedIn:
                    EmptyView()
                }
            }
            if let problem {
                StatusLabel(status: .caution, text: problem)
                    .text(.detail)
            }
            Note("Reads your workouts, routines and exercises. Writes only a new routine, and only when you save one.")
            if status == .unavailable {
                Note("There is no way to connect an account here, so only demo data can be shown.")
            }
            if status == .signedOut, methods == [.hevy, .apiKey] {
                Button("Use an API Key") { isEnteringKey = true }
                    .buttonStyle(QuietButtonStyle())
            }
            if isSignedIn {
                SyncStatus(syncedAt: syncedAt, activity: activity)
                Button("Sync Now", action: sync)
                    .buttonStyle(QuietButtonStyle())
                    .disabled(activity != .idle)
                if canDisconnect {
                    Button("Disconnect") { isConfirmingDisconnect = true }
                        .buttonStyle(QuietButtonStyle(isDestructive: true))
                        .confirmationDialog(
                            "Disconnect Hevy?", isPresented: $isConfirmingDisconnect, titleVisibility: .visible
                        ) {
                            Button("Disconnect and delete", role: .destructive, action: disconnect)
                        } message: {
                            Text("This signs you out and deletes the Hevy history stored on this device. Nothing in your Hevy account changes.")
                        }
                }
            }
        }
        .sheet(isPresented: $isEnteringKey) {
            APIKeySheet(status: status, problem: problem, connect: connectWithKey)
        }
    }

    private var isSignedIn: Bool {
        if case .signedIn = status { true } else { false }
    }

    private var statusText: LocalizedStringResource {
        switch status {
        case .unavailable: "Not set up in this build"
        case .signedOut: "Not connected"
        case .connecting: "Connecting"
        case .signedIn(let username): username.map { "Connected as \($0)" } ?? "Connected"
        }
    }
}

private struct SyncStatus: View {
    let syncedAt: Date?
    let activity: InsightsModel.Activity

    var body: some View {
        switch activity {
        case .syncing(let progress) where progress > 0:
            ProgressView(value: progress) {
                Note("Fetching your history")
            }
        case .syncing, .loading:
            HStack(spacing: 8) {
                ProgressView()
                Note("Syncing")
            }
        case .idle:
            if let syncedAt {
                Note("Last synced \(syncedAt, format: .relative(presentation: .named))")
            }
        }
    }
}

private struct HealthSection: View {
    let access: RecoveryAccess
    let dayCount: Int
    let request: () -> Void

    var body: some View {
        PageSection {
            SourceRow(title: "Apple Health", symbol: "heart.fill", status: statusText, isOn: access == .requested && dayCount > 0) {
                if access == .notRequested {
                    Button("Allow", action: request)
                        .buttonStyle(PrimaryButtonStyle(fillsWidth: false))
                        .accessibilityLabel("Allow Apple Health")
                }
            }
            Note("Sleep, heart rate variability and resting heart rate, read to compare last night with your own usual. Logged food and body weight, read to show how you are eating around your training. Health data stays on this device.")
            switch access {
            case .unavailable:
                Note("Without it, the daily call uses training load alone and says so.")
            case .notRequested:
                EmptyView()
            case .requested:
                if dayCount == 0 {
                    Note("No data came back. If you declined, allow it in Settings, under Health, Data Access & Devices. A Hevy account must be connected for it to be used.")
                }
                Button("Read Again", action: request)
                    .buttonStyle(QuietButtonStyle())
            }
        }
    }

    private var statusText: LocalizedStringResource {
        switch access {
        case .unavailable: "Not available here"
        case .notRequested: "Not connected"
        case .requested: dayCount > 0 ? "^[\(dayCount) day](inflect: true) in use" : "Nothing received"
        }
    }
}

private struct DemoSection: View {
    let isSignedIn: Bool
    @Binding var prefersDemo: Bool

    var body: some View {
        PageSection {
            Toggle(isOn: isSignedIn ? $prefersDemo : .constant(true)) {
                Text("Demo data")
                    .text(.body)
            }
            .tint(Theme.accent)
            .disabled(!isSignedIn)
            Note(
                isSignedIn
                    ? "A made-up lifter and made-up recovery numbers, run through the same rules as a real account."
                    : "On because no Hevy account is connected. A made-up lifter and made-up recovery numbers, run through the same rules as a real account."
            )
        }
    }
}

private struct PrivacySection: View {
    var body: some View {
        PageSection(title: "Your data") {
            Note("Everything is worked out on this device by fixed rules. No model is used and nothing is used for training. Hevy data is kept only to avoid fetching it again, and is deleted when you disconnect. Nothing in Hevy is ever edited: a change is saved as a new routine.")
        }
    }
}
