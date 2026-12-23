import Engine
import HevyKit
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
            List(selection: $selection) {
                SectionLabel(
                    title: "Main lifts",
                    help: "The lifts you train most: at least 3 sessions in the last 12 weeks. Stalled ones come first."
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 16, leading: Theme.margin, bottom: 4, trailing: Theme.margin))
                .selectionDisabled()
                ForEach(lifts) { lift in
                    LiftRow(
                        name: lift.name,
                        muscle: lift.primaryMuscle,
                        presentation: LiftPresentation(lift.assessment, windowDays: lift.windowDays, baselineDays: lift.baselineDays),
                        trend: lift.trend,
                        isSelected: lift.id == selection
                    )
                    .listRowBackground(
                        RoundedRectangle(cornerRadius: Theme.corner)
                            .fill(lift.id == selection ? Theme.fill : .clear)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                    )
                    .listRowSeparatorTint(Theme.hairline)
                    // Separators span the row's content, from the badge to the chevron.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
                    .listRowInsets(EdgeInsets(top: 14, leading: Theme.margin, bottom: 14, trailing: Theme.margin))
                }
            }
            .listStyle(.plain)
            .pageStyle()
            .toolbar { DemoToolbarItem(isDemo: isDemo) }
        } else if !hasContent, activity != .idle {
            SyncProgress(activity: activity)
        } else {
            ContentUnavailableView(
                "No lifts to analyse yet",
                systemImage: "dumbbell",
                description: Text("A lift shows here once it has 3 sessions in the last 12 weeks.")
            )
            .pageStyle()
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
                systemImage: "dumbbell",
                description: Text("Its charts and what most likely explains its trend show here.")
            )
            .pageStyle()
        }
    }
}

private struct LiftRow: View {
    let name: String
    let muscle: MuscleGroup?
    let presentation: LiftPresentation
    let trend: [TrendPoint]
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            ExerciseBadge()
            // The trend line is dropped for want of width, never because of one lift's long name,
            // so either every row has one or none does.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    summary
                    Spacer(minLength: 0)
                    Sparkline(points: trend)
                }
                .frame(idealWidth: 230)
                HStack(spacing: 0) {
                    summary
                    Spacer(minLength: 0)
                }
                .frame(idealWidth: 0)
            }
            RowChevron()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name)
                .text(.body)
            if let muscle {
                Text(muscle.name)
                    .text(.detail)
                    .foregroundStyle(Theme.label)
            }
            StatusLabel(status: presentation.status, text: presentation.headline)
                .text(.caption)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
