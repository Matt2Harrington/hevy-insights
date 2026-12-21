import Engine
import SwiftUI

/// Every main lift and whether it is moving. A list that pushes a detail screen on a narrow
/// window, and a list beside the detail when there is room, such as on an open iPhone Duo.
public struct InsightsLiftsView: View {
    let model: InsightsModel

    @State private var selection: LiftReport.ID?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(model: InsightsModel) {
        self.model = model
    }

    public var body: some View {
        let lifts = model.content?.lifts ?? []
        NavigationSplitView {
            LiftList(
                lifts: lifts, isDemo: model.content?.isDemo ?? false, activity: model.activity,
                hasContent: model.content != nil, selection: $selection
            )
            .refreshable { await model.reload() }
            .navigationTitle("Lifts")
            .navigationBarTitleDisplayMode(.inline)
        } detail: {
            LiftDetailPane(lift: lifts.first { $0.id == selection }, model: model)
        }
        .sensoryFeedback(.selection, trigger: selection)
        // With room for both panes, show the first lift instead of an empty detail.
        .onChange(of: horizontalSizeClass, initial: true) { selectFirstIfWide(lifts) }
        .onChange(of: lifts.map(\.id)) { _, ids in
            if let selection, !ids.contains(selection) { self.selection = nil }
            selectFirstIfWide(lifts)
        }
    }

    private func selectFirstIfWide(_ lifts: [LiftReport]) {
        if horizontalSizeClass == .regular, selection == nil {
            selection = lifts.first?.id
        }
    }
}

private struct LiftList: View {
    let lifts: [LiftReport]
    let isDemo: Bool
    let activity: InsightsModel.Activity
    let hasContent: Bool
    @Binding var selection: LiftReport.ID?

    var body: some View {
        if !lifts.isEmpty {
            List(lifts, selection: $selection) { lift in
                LiftRow(
                    name: lift.name,
                    presentation: LiftPresentation(lift.assessment, windowDays: lift.windowDays, baselineDays: lift.baselineDays),
                    latest: lift.trend.last?.estimate.value,
                    trend: lift.trend,
                    isSelected: lift.id == selection
                )
                .listRowBackground(lift.id == selection ? Theme.surfaceRaised : Theme.page)
                .listRowSeparatorTint(Theme.hairline)
                .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
            }
            .listStyle(.plain)
            .pageBackground()
            .toolbar {
                if isDemo {
                    ToolbarItem(placement: .topBarTrailing) { DemoBadge() }
                }
            }
        } else if !hasContent, activity != .idle {
            SyncProgress(activity: activity)
                .pageBackground()
        } else {
            ContentUnavailableView(
                "No lifts to analyse yet",
                systemImage: "chart.line.uptrend.xyaxis",
                description: Text("A lift shows here once it has 3 sessions in the last 12 weeks.")
            )
            .pageBackground()
        }
    }
}

private struct LiftDetailPane: View {
    let lift: LiftReport?
    let model: InsightsModel

    var body: some View {
        if let lift {
            LiftDetailView(lift: lift, model: model)
        } else {
            ContentUnavailableView(
                "Pick a lift",
                systemImage: "chart.line.uptrend.xyaxis",
                description: Text("Its charts and what most likely explains its trend show here.")
            )
            .pageBackground()
        }
    }
}

private struct LiftRow: View {
    let name: String
    let presentation: LiftPresentation
    let latest: Double?
    let trend: [TrendPoint]
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // The trend line is dropped where the text would have to wrap to make room for it,
            // such as the narrow list column beside an open lift.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    summary
                    Spacer(minLength: 8)
                    Sparkline(points: trend)
                }
                HStack(spacing: 0) {
                    summary
                    Spacer(minLength: 0)
                }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name)
                .font(.headline)
            StatusLabel(status: presentation.status, text: presentation.headline)
                .font(.subheadline)
            if let latest {
                Text("Estimated 1RM \(Format.weight(latest))\(presentation.change.map { " (\($0))" } ?? "")")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text(presentation.evidence)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
