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
                TodayPanels(
                    briefing: content.today, lifts: content.lifts, routines: content.routines,
                    hasHealthAccess: model.recovery.access == .requested,
                    showsNutrition: model.nutrition != nil || content.isDemo, isDemo: content.isDemo,
                    plannedRoutineID: $model.plannedRoutineID
                )
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Shows a screen's panels once there is something to show, and a plain state until then.
struct LoadedContent<Panels: View>: View {
    let model: InsightsModel
    let emptyTitle: LocalizedStringResource
    @ViewBuilder let panels: (InsightsContent) -> Panels

    var body: some View {
        if let content = model.content {
            ScrollView {
                VStack(spacing: Theme.gap) {
                    if let problem = model.syncError, !content.isDemo {
                        SyncNotice(message: problem)
                    }
                    panels(content)
                    Disclaimer()
                }
            }
            .contentMargins(16, for: .scrollContent)
            .refreshable { await model.reload() }
            .pageBackground()
            .toolbar {
                if content.isDemo {
                    ToolbarItem(placement: .topBarTrailing) { DemoBadge() }
                }
            }
        } else if model.activity != .idle {
            SyncProgress(activity: model.activity)
                .pageBackground()
        } else {
            ContentUnavailableView {
                Label {
                    Text(emptyTitle)
                } icon: {
                    Image(systemName: "figure.strengthtraining.traditional")
                }
            } description: {
                Text(model.syncError ?? "Log a few workouts in Hevy, then sync from the Sources tab.")
            }
            .pageBackground()
        }
    }
}

struct SyncProgress: View {
    let activity: InsightsModel.Activity

    var body: some View {
        VStack(spacing: 12) {
            if case .syncing(let progress) = activity, progress > 0 {
                ProgressView(value: progress)
                    .frame(maxWidth: 220)
                    .tint(Theme.accent)
            } else {
                ProgressView()
            }
            Text("Syncing your Hevy history")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct TodayPanels: View {
    let briefing: TodayBriefing
    let lifts: [LiftReport]
    let routines: [RoutineChoice]
    let hasHealthAccess: Bool
    /// False when the host has no food log, so nothing about food is shown at all.
    let showsNutrition: Bool
    let isDemo: Bool
    @Binding var plannedRoutineID: String?

    var body: some View {
        BalancedColumns {
            CallCard(result: briefing.result)
                .entrance(order: 0)
            InsightsCard(today: briefing, lifts: lifts)
                .entrance(order: 1)
            if briefing.recovery.isEmpty {
                NoRecoveryCard(hasAccess: hasHealthAccess)
                    .entrance(order: 2)
            } else {
                RecoveryCard(trends: briefing.recovery, drivers: briefing.result.drivers)
                    .entrance(order: 2)
            }
            LoadCard(
                weeks: briefing.loadWeeks, usual: briefing.usualWeek,
                driver: briefing.result.drivers.first { $0.input == .trainingLoad },
                isForPlannedMuscles: briefing.loadIsForPlannedMuscles
            )
            .entrance(order: 3)
            if let nutrition = briefing.nutrition {
                NutritionCard(summary: nutrition)
                    .entrance(order: 4)
            } else if showsNutrition {
                NoNutritionCard()
                    .entrance(order: 4)
            }
            if !briefing.liftVolumes.isEmpty {
                LiftVolumeCard(volumes: briefing.liftVolumes, days: briefing.volumeDays)
                    .entrance(order: 5)
            }
            PlanCard(
                plan: briefing.plan, wasPicked: briefing.planWasPicked || isDemo, routines: routines,
                plannedRoutineID: $plannedRoutineID
            )
            .entrance(order: 6)
        }
    }
}

// MARK: The call

private struct CallCard: View {
    let result: DailyCallResult

    var body: some View {
        let presentation = CallPresentation(result.call)
        VStack(alignment: .leading, spacing: 12) {
            Text("Today's call")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: presentation.status.symbol)
                    .font(.title)
                    .foregroundStyle(presentation.status.tint)
                    .accessibilityHidden(true)
                Text(presentation.title)
                    .font(.largeTitle.bold())
            }
            Text(presentation.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !result.drivers.isEmpty {
                LeanStrip(drivers: result.drivers)
            }
            if let confidence = result.confidence {
                ConfidenceBadge(confidence: confidence)
            }
            ForEach(result.limitations, id: \.self) { limitation in
                Label {
                    Text(limitation.note)
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

/// Every input to the call at a glance: its value and which way it leans.
private struct LeanStrip: View {
    let drivers: [DailyCallResult.Driver]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(drivers) { driver in
                LeanCell(driver: DriverPresentation(driver))
            }
        }
    }
}

private struct LeanCell: View {
    let driver: DriverPresentation

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: driver.lean.symbol)
                .foregroundStyle(driver.lean.tint)
            Text(driver.value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(driver.shortName)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(Theme.surfaceRaised, in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(driver.name)): \(driver.value). \(Text(driver.leanLabel))"))
    }
}

// MARK: Insights

private struct InsightsCard: View {
    let today: TodayBriefing
    let lifts: [LiftReport]

    var body: some View {
        let insights = Insight.all(today: today, lifts: lifts)
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(text: "Insights")
            if insights.isEmpty {
                Text("Nothing stands out against your usual today.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(insights) { insight in
                InsightRow(insight: insight)
            }
        }
        .card()
    }
}

private struct InsightRow: View {
    let insight: Insight

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: insight.status.symbol)
                .foregroundStyle(insight.status.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(insight.title)
                    .font(.subheadline.weight(.semibold))
                Text(insight.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Recovery

private enum RecoveryText {
    static func name(_ input: DailyCallResult.Input) -> LocalizedStringResource {
        switch input {
        case .sleep: "Sleep"
        case .hrv: "HRV"
        case .restingHeartRate: "Resting HR"
        case .trainingLoad: "Load"
        }
    }

    /// A value on a chart axis: the unit, and no more decimals than the gridline needs.
    @MainActor
    static func axis(_ value: Double, for input: DailyCallResult.Input) -> String {
        switch input {
        case .sleep: "\(ChartAxis.plain(value)) h"
        case .hrv: "\(ChartAxis.plain(value)) ms"
        case .restingHeartRate: "\(ChartAxis.plain(value)) bpm"
        case .trainingLoad: ChartAxis.plain(value)
        }
    }

    @MainActor
    static func value(_ value: Double, for input: DailyCallResult.Input) -> String {
        switch input {
        case .sleep: "\(Format.decimal(value)) h"
        case .hrv: "\(Format.decimal(value, places: 0)) ms"
        case .restingHeartRate: "\(Format.decimal(value, places: 0)) bpm"
        case .trainingLoad: Format.decimal(value, places: 0)
        }
    }
}

private struct RecoveryCard: View {
    let trends: [RecoveryTrend]
    let drivers: [DailyCallResult.Driver]

    @State private var metric = DailyCallResult.Input.sleep
    @State private var selectedDate: Date?

    var body: some View {
        let trend = trends.first { $0.input == metric } ?? trends[0]
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(text: "Recovery", caption: "Each night against your own last 4 weeks")
            RecoveryChart(
                trend: trend, driver: drivers.first { $0.input == trend.input }, selectedDate: $selectedDate
            ) {
                ChipPicker(
                    options: trends.map { ChipOption(value: $0.input, title: RecoveryText.name($0.input)) },
                    selection: $metric
                )
            }
        }
        .card()
        .onChange(of: metric) { selectedDate = nil }
    }
}

private struct RecoveryChart<Chips: View>: View {
    let trend: RecoveryTrend
    let driver: DailyCallResult.Driver?
    @Binding var selectedDate: Date?
    /// The pills that choose the measurement, placed straight under the plot.
    @ViewBuilder let chips: Chips

    var body: some View {
        let points = trend.points.map { SeriesPoint(date: $0.date, value: $0.value) }
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: points) }
        let shown = picked ?? points.last
        VStack(alignment: .leading, spacing: 10) {
            if let shown {
                ChartReadout(
                    value: RecoveryText.value(shown.value, for: trend.input),
                    caption: picked == nil && trend.lastNight != nil
                        ? Text("Last night") : Text(shown.date, format: .dateTime.weekday(.wide).day().month())
                )
            }
            if picked == nil, let driver {
                let presentation = DriverPresentation(driver)
                StatusLabel(status: presentation.lean, text: presentation.comparison)
                    .font(.subheadline)
            }
            LineChartView(
                points: points,
                band: trend.baseline.map { ($0.mean - $0.spread)...($0.mean + $0.spread) },
                reference: trend.baseline.map {
                    ReferenceLine(
                        value: $0.mean, label: String(localized: "Usual \(RecoveryText.value($0.mean, for: trend.input))")
                    )
                },
                marksEveryPoint: false,
                yLabel: { RecoveryText.axis($0, for: trend.input) },
                selection: $selectedDate
            )
            .frame(height: 170)
            .animation(.smooth(duration: 0.3), value: trend.input)
            chips
            Text(
                trend.baseline == nil
                    ? "Not enough days yet to show a usual range. 14 are needed."
                    : "Shaded: your usual range, one standard deviation either side of your 4-week average."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private struct NoRecoveryCard: View {
    let hasAccess: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(text: "Recovery")
            Text(
                hasAccess
                    ? "Apple Health returned no sleep, heart rate variability or resting heart rate for the last 5 weeks. The call above uses training load alone."
                    : "No recovery data yet. Allow Apple Health in the Sources tab to add sleep, heart rate variability and resting heart rate to the call."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .card()
    }
}

// MARK: Training load

private struct LoadCard: View {
    let weeks: [WeekVolume]
    let usual: UsualWeek?
    let driver: DailyCallResult.Driver?
    let isForPlannedMuscles: Bool

    @State private var selectedDate: Date?

    var body: some View {
        let bars = weeks.map { SeriesPoint(date: $0.end, value: Double($0.sets)) }
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: bars) }
        let shown = picked ?? bars.last
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(
                text: "Training load",
                caption: isForPlannedMuscles
                    ? "Working sets a week for the muscles in today's session"
                    : "Working sets a week across all training"
            )
            if let shown {
                ChartReadout(
                    value: Format.inflected("^[\(Int(shown.value)) set](inflect: true)"),
                    caption: picked == nil
                        ? Text("Last 7 days") : Text("7 days to \(shown.date, format: .dateTime.day().month())")
                )
            }
            if picked == nil, let driver {
                let presentation = DriverPresentation(driver)
                StatusLabel(status: presentation.lean, text: presentation.comparison)
                    .font(.subheadline)
            }
            BarChartView(
                bars: bars,
                emphasized: bars.last?.date,
                reference: usual.map {
                    ReferenceLine(value: $0.sets, label: String(localized: "Usual \(Format.decimal($0.sets))"))
                },
                edgePadding: 3.5 * 86_400,
                selection: $selectedDate
            )
            .frame(height: 170)
            if usual == nil {
                Text("Not enough earlier weeks yet to know what a usual week is.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

// MARK: Nutrition

/// Logged food: one nutrient charted by day, and the week's macros beside it.
private struct NutritionCard: View {
    let summary: NutritionSummary

    @State private var nutrient = Nutrient.energy
    @State private var selectedDate: Date?

    var body: some View {
        let trend = summary.trend(for: nutrient) ?? summary.trends[0]
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(
                text: "Nutrition",
                caption: "What you logged each day, against your own \(summary.usualDays / 7) weeks before"
            )
            NutritionChart(trend: trend, summary: summary, selectedDate: $selectedDate)
            ChipPicker(
                options: summary.trends.map { ChipOption(value: $0.nutrient, title: NutritionPresentation.name($0.nutrient)) },
                selection: $nutrient
            )
            if summary.hasEnoughRecentDays {
                MacroTiles(summary: summary)
            }
            Text("Today is left out until the day is over, and days that look partly logged are skipped. A food log is an estimate.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
        .onChange(of: nutrient) { selectedDate = nil }
    }
}

private struct NutritionChart: View {
    let trend: NutritionSummary.Trend
    let summary: NutritionSummary
    @Binding var selectedDate: Date?

    var body: some View {
        let bars = trend.days.map { SeriesPoint(date: $0.date, value: $0.value) }
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: bars) }
        VStack(alignment: .leading, spacing: 10) {
            if let picked {
                ChartReadout(
                    value: NutritionPresentation.value(picked.value, for: trend.nutrient),
                    caption: Text(picked.date, format: .dateTime.weekday(.wide).day().month())
                )
            } else if let recent = trend.recent {
                ChartReadout(
                    value: NutritionPresentation.value(recent, for: trend.nutrient),
                    caption: Text("Daily average, last \(summary.recentDays) days")
                )
                if let comparison = NutritionPresentation.comparison(trend) {
                    StatusLabel(status: comparison.status, text: comparison.text)
                        .font(.subheadline)
                }
            } else {
                Text("^[\(summary.recentDaysLogged) day](inflect: true) logged in the last \(summary.recentDays). \(summary.recentDaysNeeded) are needed for an average.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            BarChartView(
                bars: bars,
                emphasizedFrom: summary.recentStart,
                reference: trend.usual.map {
                    ReferenceLine(
                        value: $0.mean,
                        label: String(localized: "Usual \(NutritionPresentation.value($0.mean, for: trend.nutrient))")
                    )
                },
                barWidth: 7,
                edgePadding: 0.75 * 86_400,
                yLabel: { NutritionPresentation.value($0, for: trend.nutrient) },
                selection: $selectedDate
            )
            .frame(height: 170)
            .animation(.smooth(duration: 0.3), value: trend.nutrient)
            if trend.usual == nil {
                Text("Not enough earlier days logged yet to know your usual.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The week's three macros side by side: grams a day, and each one's share of energy.
private struct MacroTiles: View {
    let summary: NutritionSummary

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                tile(.protein, share: summary.split?.protein, perKg: summary.protein?.gramsPerKg)
                tile(.carbs, share: summary.split?.carbs, perKg: nil)
                tile(.fat, share: summary.split?.fat, perKg: nil)
            }
        }
    }

    private func tile(_ nutrient: Nutrient, share: Double?, perKg: Double?) -> StatTile {
        let caption: String? =
            switch (share, perKg) {
            case (let share?, let perKg?):
                String(localized: "\(Format.percent(share)) of kcal\n\(Format.decimal(perKg)) g per kg")
            case (let share?, nil): String(localized: "\(Format.percent(share)) of kcal")
            case (nil, let perKg?): String(localized: "\(Format.decimal(perKg)) g per kg")
            case (nil, nil): nil
            }
        return StatTile(
            label: NutritionPresentation.name(nutrient),
            value: summary.trend(for: nutrient)?.recent.map { Format.grams($0) } ?? "–",
            caption: caption
        )
    }
}

private struct NoNutritionCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(text: "Nutrition")
            Text("No food log for the last 5 weeks. Meals logged in an app that shares with Apple Health show up here as calories, protein, carbs and fat.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

// MARK: Volume by lift

private struct LiftVolumeCard: View {
    let volumes: [LiftVolume]
    let days: Int

    var body: some View {
        let top = volumes.first?.tonnageKg ?? 1
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(text: "Volume by lift", caption: "Weight × reps over the last \(days) days")
            ForEach(volumes) { volume in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(volume.name)
                            .font(.subheadline)
                        Spacer(minLength: 8)
                        Text(Format.tonnage(volume.tonnageKg))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                    RankedBar(fraction: volume.tonnageKg / top)
                        .fill(Theme.series)
                        .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}

// MARK: Today's session

private struct PlanCard: View {
    let plan: PlannedSession?
    let wasPicked: Bool
    let routines: [RoutineChoice]
    @Binding var plannedRoutineID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                CardTitle(text: "Today's session")
                Spacer(minLength: 8)
                if !routines.isEmpty {
                    Menu {
                        Picker("Session", selection: $plannedRoutineID) {
                            Text("Suggested").tag(String?.none)
                            ForEach(routines) { routine in
                                Text(routine.title).tag(String?.some(routine.id))
                            }
                        }
                    } label: {
                        Text("Change")
                            .font(.subheadline.weight(.medium))
                    }
                    .tint(Theme.accent)
                }
            }
            if let plan {
                Text(plan.title)
                    .font(.title3.bold())
                ForEach(plan.exercises) { exercise in
                    PlanRow(exercise: exercise)
                }
                if !wasPicked {
                    Text("A suggestion: the routine you have gone longest without. Hevy has no schedule to read, so change it if you are doing something else.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("No routine used in the last 4 weeks, so there is no session to suggest. Training load above covers all your training.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private struct PlanRow: View {
    let exercise: PlannedSession.Exercise

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(exercise.name)
                .font(.subheadline)
            Spacer(minLength: 8)
            Text(summary)
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    /// Sets, reps and weight as Hevy writes them, leaving out whatever the routine does not set.
    private var summary: String {
        var text = exercise.reps.map { "\(exercise.sets) × \($0)" } ?? Format.inflected("^[\(exercise.sets) set](inflect: true)")
        if let weight = exercise.weightKg, weight > 0 { text += " · \(Format.weight(weight))" }
        return text
    }
}
