import Engine
import InsightsData
import SwiftUI

/// The daily call, the charts behind it, and today's session.
public struct InsightsTodayView: View {
    let model: InsightsModel

    public init(model: InsightsModel) {
        self.model = model
    }

    public var body: some View {
        @Bindable var model = model
        NavigationStack {
            LoadedContent(model: model, emptyTitle: "No Hevy history yet") { content in
                TodaySections(
                    briefing: content.today, lifts: content.lifts, trials: content.trials, routines: content.routines,
                    hasHealthAccess: model.recovery.access == .requested,
                    showsNutrition: model.nutrition != nil || content.isDemo, isDemo: content.isDemo,
                    stopFollowing: { id in Task { await model.stopFollowing(id) } },
                    plannedRoutineID: $model.plannedRoutineID
                )
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: LiftReport.ID.self) { id in
                if let lift = model.content?.lifts.first(where: { $0.id == id }) {
                    LiftDetailView(lift: lift, model: model, tab: .analysis)
                }
            }
            .navigationDestination(for: CorrelationFinding.ID.self) { id in
                if let content = model.content, let finding = content.today.correlations.first(where: { $0.id == id }) {
                    CorrelationDetailView(finding: finding, isDemo: content.isDemo)
                }
            }
        }
    }
}

private struct TodaySections: View {
    let briefing: TodayBriefing
    let lifts: [LiftReport]
    let trials: [TrialReport]
    let routines: [RoutineChoice]
    let hasHealthAccess: Bool
    /// False when the host has no food log, so nothing about food is shown at all.
    let showsNutrition: Bool
    let isDemo: Bool
    let stopFollowing: (TrialReport.ID) -> Void
    @Binding var plannedRoutineID: String?

    var body: some View {
        let shownLifts = LiftCardsSection.shown(lifts)
        BalancedColumns {
            CallSection(result: briefing.result)
                .entrance(order: 0)
            if !shownLifts.isEmpty {
                LiftCardsSection(lifts: shownLifts, isBackingOff: briefing.result.call == .backOff)
                    .entrance(order: 1)
            }
            InsightsSection(insights: Insight.all(today: briefing))
                .entrance(order: 1)
            if !trials.isEmpty {
                TrialsSection(trials: trials, stopFollowing: isDemo ? nil : stopFollowing)
                    .entrance(order: 1)
            }
            WeekSection(week: briefing.week)
                .entrance(order: 2)
            RecoverySection(trends: briefing.recovery, drivers: briefing.result.drivers, hasAccess: hasHealthAccess)
                .entrance(order: 3)
            LoadSection(
                weeks: briefing.loadWeeks, usual: briefing.usualWeek,
                driver: briefing.result.drivers.first { $0.input == .trainingLoad },
                isForPlannedMuscles: briefing.loadIsForPlannedMuscles
            )
            .entrance(order: 4)
            if showsNutrition {
                NutritionSection(summary: briefing.nutrition)
                    .entrance(order: 5)
            }
            if !briefing.liftVolumes.isEmpty {
                LiftVolumeSection(volumes: briefing.liftVolumes, days: briefing.volumeDays)
                    .entrance(order: 6)
            }
            PlanSection(
                plan: briefing.plan, wasPicked: briefing.planWasPicked || isDemo, routines: routines,
                nextMedals: lifts.compactMap(\.nextMedal), isBackingOff: briefing.result.call == .backOff,
                plannedRoutineID: $plannedRoutineID
            )
            .entrance(order: 7)
            // Last, because its height changes with the chip picked. Anything after it could
            // move to the other column.
            CorrelationsSection(findings: briefing.correlations)
                .entrance(order: 8)
        }
    }
}
