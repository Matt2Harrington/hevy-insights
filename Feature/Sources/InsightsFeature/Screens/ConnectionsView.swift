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
            ScrollView {
                VStack(spacing: Theme.gap) {
                    BalancedColumns {
                        HevyCard(
                            status: model.hevy.status, problem: model.hevy.lastError ?? model.syncError,
                            canDisconnect: model.hevy.canDisconnect, syncedAt: model.content?.syncedAt,
                            activity: model.activity,
                            connect: { Task { await model.connectHevy() } },
                            sync: { Task { await model.reload() } },
                            disconnect: { Task { await model.disconnectHevy() } }
                        )
                        .entrance(order: 0)
                        HealthCard(
                            access: model.recovery.access, dayCount: max(model.healthDayCount, model.nutritionDayCount),
                            request: { Task { await model.requestHealthAccess() } }
                        )
                        .entrance(order: 1)
                        DemoCard(isSignedIn: model.isSignedIn, prefersDemo: $model.prefersDemo)
                            .entrance(order: 2)
                        PrivacyCard()
                            .entrance(order: 3)
                    }
                    Disclaimer()
                }
            }
            .contentMargins(16, for: .scrollContent)
            .pageBackground()
            .navigationTitle("Sources")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct SourceHeader: View {
    let title: LocalizedStringResource
    let symbol: String
    let status: StatusStyle
    let statusText: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(Theme.accent)
            }
            .font(.headline)
            StatusLabel(status: status, text: statusText)
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HevyCard: View {
    let status: HevyAccountStatus
    let problem: LocalizedStringResource?
    let canDisconnect: Bool
    let syncedAt: Date?
    let activity: InsightsModel.Activity
    let connect: () -> Void
    let sync: () -> Void
    let disconnect: () -> Void

    @State private var isConfirmingDisconnect = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SourceHeader(title: "Hevy", symbol: "figure.strengthtraining.traditional", status: statusStyle, statusText: statusText)
            Text("Reads your workouts, routines and exercises. Writes only a new routine, and only when you save one.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let problem {
                StatusLabel(status: .caution, text: problem)
                    .font(.footnote)
            }
            switch status {
            case .unavailable:
                Text("This build has no Hevy app configured, so it can only show demo data. The README explains how to add one.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case .signedOut:
                Button("Connect with Hevy", action: connect)
                    .buttonStyle(PrimaryButtonStyle())
            case .connecting:
                ProgressView()
                    .frame(maxWidth: .infinity)
            case .signedIn:
                SyncStatus(syncedAt: syncedAt, activity: activity)
                Button("Sync now", action: sync)
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(activity != .idle)
                if canDisconnect {
                    Button("Disconnect") { isConfirmingDisconnect = true }
                        .buttonStyle(SecondaryButtonStyle(isDestructive: true))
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
        .card()
    }

    private var statusStyle: StatusStyle {
        switch status {
        case .signedIn: StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.good)
        case .unavailable, .signedOut, .connecting: StatusStyle(symbol: "circle.dashed", tint: Theme.neutral)
        }
    }

    private var statusText: LocalizedStringResource {
        switch status {
        case .unavailable: "Sign-in is not set up in this build"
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
                Text("Fetching your history")
                    .font(.footnote)
            }
            .tint(Theme.accent)
        case .syncing, .loading:
            Label {
                Text("Syncing")
            } icon: {
                ProgressView()
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        case .idle:
            if let syncedAt {
                Text("Last synced \(syncedAt, format: .relative(presentation: .named))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HealthCard: View {
    let access: RecoveryAccess
    let dayCount: Int
    let request: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SourceHeader(title: "Apple Health", symbol: "heart.text.square.fill", status: statusStyle, statusText: statusText)
            Text("Sleep, heart rate variability and resting heart rate, read to compare last night with your own usual. Logged food and body weight, read to show how you are eating around your training. Health data stays on this device.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            switch access {
            case .unavailable:
                Text("Without it, the daily call uses training load alone and says so.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case .notRequested:
                Button("Allow Apple Health", action: request)
                    .buttonStyle(PrimaryButtonStyle())
            case .requested:
                if dayCount == 0 {
                    Text("No data came back. If you declined, allow it in Settings, under Health, Data Access & Devices. A Hevy account must be connected for it to be used.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("Read again", action: request)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .card()
    }

    private var statusStyle: StatusStyle {
        access == .requested && dayCount > 0
            ? StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.good)
            : StatusStyle(symbol: "circle.dashed", tint: Theme.neutral)
    }

    private var statusText: LocalizedStringResource {
        switch access {
        case .unavailable: "Not available here"
        case .notRequested: "Not connected"
        case .requested: dayCount > 0 ? "^[\(dayCount) day](inflect: true) in use" : "Nothing received"
        }
    }
}

private struct DemoCard: View {
    let isSignedIn: Bool
    @Binding var prefersDemo: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SourceHeader(
                title: "Demo data", symbol: "testtube.2",
                status: isOn ? StatusStyle(symbol: "checkmark.circle.fill", tint: Theme.warning) : StatusStyle(symbol: "circle.dashed", tint: Theme.neutral),
                statusText: isOn ? "On screen now" : "Off"
            )
            Text("A made-up lifter and made-up recovery numbers, run through the same rules as a real account.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if isSignedIn {
                Toggle("Show demo data", isOn: $prefersDemo)
                    .tint(Theme.accent)
            } else {
                Text("On because no Hevy account is connected.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var isOn: Bool { !isSignedIn || prefersDemo }
}

private struct PrivacyCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(text: "Your data")
            Text("Everything is worked out on this device by fixed rules. No model is used and nothing is used for training. Hevy data is kept only to avoid fetching it again, and is deleted when you disconnect. Nothing in Hevy is ever edited: a change is saved as a new routine.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}
