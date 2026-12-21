import Engine
import InsightsData
import SwiftUI

/// One lift: its charts, the stall call with its evidence, and what most likely explains a stall.
struct LiftDetailView: View {
    let lift: LiftReport
    let model: InsightsModel

    @State private var previewed: RoutineChange?

    var body: some View {
        let presentation = LiftPresentation(lift.assessment, windowDays: lift.windowDays, baselineDays: lift.baselineDays)
        ScrollView {
            VStack(spacing: Theme.gap) {
                LiftChartCard(lift: lift)
                    .entrance(order: 0)
                BalancedColumns {
                    StatusCard(presentation: presentation, confidence: lift.assessment.confidence)
                        .entrance(order: 1)
                    RecordsCard(lift: lift, change: presentation.change)
                        .entrance(order: 2)
                    if lift.assessment.status == .stalled {
                        AnalysisCard(likely: lift.likelyFindings, other: lift.otherFindings) { previewed = $0 }
                            .entrance(order: 3)
                    }
                }
                Disclaimer()
            }
        }
        .contentMargins(16, for: .scrollContent)
        .pageBackground()
        .navigationTitle(lift.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewed) { change in
            RoutineChangeView(change: change, liftName: lift.name, model: model)
        }
    }
}

// MARK: Chart

private enum LiftMetric: Hashable {
    case estimate, topWeight, sessionVolume, sessionsPerWeek
}

private enum ChartRange: Hashable {
    case threeMonths, all

    var title: LocalizedStringResource {
        switch self {
        case .threeMonths: "3 months"
        case .all: "All time"
        }
    }
}

/// One chart with a row of pills under it to choose what it plots, the way Hevy's exercise page works.
private struct LiftChartCard: View {
    let lift: LiftReport

    @State private var metric = LiftMetric.estimate
    @State private var range = ChartRange.threeMonths
    @State private var selectedDate: Date?

    private static let metrics: [ChipOption<LiftMetric>] = [
        ChipOption(value: .estimate, title: "One rep max"),
        ChipOption(value: .topWeight, title: "Top set weight"),
        ChipOption(value: .sessionVolume, title: "Session volume"),
        ChipOption(value: .sessionsPerWeek, title: "Sessions a week"),
    ]

    var body: some View {
        let points = self.points
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: points) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                if let shown = picked ?? points.last {
                    ChartReadout(value: value(of: shown), caption: caption(for: shown, isLatest: picked == nil))
                } else {
                    Text("Nothing to plot in this range.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if metric != .sessionsPerWeek {
                    Menu {
                        Picker("Range", selection: $range) {
                            Text(ChartRange.threeMonths.title).tag(ChartRange.threeMonths)
                            Text(ChartRange.all.title).tag(ChartRange.all)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(range.title)
                            Image(systemName: "chevron.down")
                                .imageScale(.small)
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    .tint(Theme.accent)
                }
            }
            chart(points)
                .frame(height: 230)
            ChipPicker(options: Self.metrics, selection: $metric)
            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
        .onChange(of: metric) { selectedDate = nil }
        .onChange(of: range) { selectedDate = nil }
    }

    @ViewBuilder
    private func chart(_ points: [SeriesPoint]) -> some View {
        switch metric {
        case .estimate, .topWeight:
            LineChartView(
                points: points,
                window: lift.assessment.evidence.map { $0.windowStart...lift.assessedAt },
                reference: metric == .estimate ? earlierBest : nil,
                yLabel: Format.displayWeight,
                selection: $selectedDate
            )
        case .sessionVolume:
            BarChartView(
                bars: points, barWidth: 8, edgePadding: 3 * 86_400, yLabel: Format.displayWeight, selection: $selectedDate
            )
        case .sessionsPerWeek:
            BarChartView(bars: points, edgePadding: 3.5 * 86_400, selection: $selectedDate)
        }
    }

    /// The selected measure as chart points, in the unit weights are displayed in.
    private var points: [SeriesPoint] {
        let all: [SeriesPoint] =
            switch metric {
            case .estimate:
                lift.trend.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.estimate.value)) }
            case .topWeight:
                lift.trend.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.estimate.weightKg)) }
            case .sessionVolume:
                lift.sessionVolumes.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.tonnageKg)) }
            case .sessionsPerWeek:
                lift.weeks.map { SeriesPoint(date: $0.end, value: Double($0.sessions)) }
            }
        guard metric != .sessionsPerWeek, range == .threeMonths else { return all }
        let start = lift.assessedAt.addingTimeInterval(-91 * 86_400)
        return all.filter { $0.date >= start }
    }

    private var earlierBest: ReferenceLine? {
        lift.assessment.evidence.map {
            ReferenceLine(
                value: Format.weightValue($0.baselineBest.value),
                label: String(localized: "Best before: \(Format.weight($0.baselineBest.value))")
            )
        }
    }

    private func value(of point: SeriesPoint) -> String {
        switch metric {
        case .estimate, .topWeight:
            lift.trend.first { $0.date == point.date }.map {
                Format.weight(metric == .estimate ? $0.estimate.value : $0.estimate.weightKg)
            } ?? ""
        case .sessionVolume:
            lift.sessionVolumes.first { $0.date == point.date }.map { Format.tonnage($0.tonnageKg) } ?? ""
        case .sessionsPerWeek:
            Format.inflected("^[\(Int(point.value)) session](inflect: true)")
        }
    }

    private func caption(for point: SeriesPoint, isLatest: Bool) -> Text {
        // Hevy heads its chart with the value and its date, nothing more.
        switch metric {
        case .estimate, .topWeight, .sessionVolume:
            return Text(point.date, format: .dateTime.day().month(.abbreviated))
        case .sessionsPerWeek:
            return isLatest ? Text("Last 7 days") : Text("7 days to \(point.date, format: .dateTime.day().month())")
        }
    }

    private var footnote: LocalizedStringResource {
        switch metric {
        case .estimate:
            lift.assessment.evidence == nil
                ? "Estimated from each session's best set of 12 reps or fewer."
                : "Estimated from each session's best set. Shaded: the \(lift.windowDays / 7) weeks being judged. Dashed: the best in the \(lift.baselineDays / 7) weeks before."
        case .topWeight:
            "The weight of each session's best set."
        case .sessionVolume:
            "Weight × reps across working sets. Warm-ups are left out."
        case .sessionsPerWeek:
            "Sessions of this lift in each of the last 12 weeks, counted back from today."
        }
    }
}

// MARK: Cards

/// The stall call and the numbers behind it.
private struct StatusCard: View {
    let presentation: LiftPresentation
    let confidence: Confidence?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatusLabel(status: presentation.status, text: presentation.headline)
                .font(.title3.bold())
            Text(presentation.evidence)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let confidence {
                ConfidenceBadge(confidence: confidence)
                    .padding(.top, 2)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct RecordsCard: View {
    let lift: LiftReport
    let change: String?

    var body: some View {
        let latest = lift.trend.last
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: "Numbers")
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    StatTile(
                        label: "Estimated 1RM",
                        value: latest.map { Format.weight($0.estimate.value) } ?? "–",
                        caption: change.map { String(localized: "\($0) on the \(lift.baselineDays / 7) weeks before") }
                    )
                    StatTile(
                        label: "Best estimated 1RM",
                        value: lift.record.map { Format.weight($0.estimate.value) } ?? "–",
                        caption: lift.record?.date.formatted(.dateTime.day().month().year())
                    )
                }
                GridRow {
                    StatTile(
                        label: "Latest top set",
                        value: latest.map { "\(Format.weight($0.estimate.weightKg)) × \($0.estimate.reps)" } ?? "–",
                        caption: latest?.date.formatted(.dateTime.day().month())
                    )
                    StatTile(
                        label: "Sessions",
                        value: "\(lift.weeks.reduce(0) { $0 + $1.sessions })",
                        caption: String(localized: "in the last \(lift.weeks.count) weeks")
                    )
                }
            }
        }
        .card()
    }
}

/// The explanations tested against a stalled lift.
private struct AnalysisCard: View {
    let likely: [FindingReport]
    let other: [Finding]
    let preview: (RoutineChange) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(text: likely.isEmpty ? "Nothing checked so far explains it" : "What most likely explains it")
            ForEach(likely) { report in
                LikelyFindingRow(finding: FindingPresentation(report.finding), change: report.change, preview: preview)
            }
            ForEach(other) { finding in
                OtherFindingRow(finding: FindingPresentation(finding), wasTested: finding.verdict == .doesNotHold)
            }
            Text("Not checked yet: recovery, fatigue, exercise order and body weight. A pattern here is consistent with the stall. It does not prove a cause.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct LikelyFindingRow: View {
    let finding: FindingPresentation
    let change: RoutineChange?
    let preview: (RoutineChange) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(finding.title)
                .font(.subheadline.weight(.semibold))
            Text(finding.evidence)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let confidence = finding.confidence {
                ConfidenceBadge(confidence: confidence)
            }
            Label {
                Text(finding.suggestion)
            } icon: {
                Image(systemName: "lightbulb.fill")
                    .foregroundStyle(Theme.accent)
            }
            .font(.footnote.weight(.medium))
            if let change {
                Button("Preview routine change") { preview(change) }
                    .buttonStyle(SecondaryButtonStyle())
            } else if finding.id != .nutrition {
                // Food is not changed through a routine, so that finding never has a preview to miss.
                Text("No routine of yours can be copied for this change, so there is nothing to preview.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceRaised, in: .rect(cornerRadius: 10))
    }
}

private struct OtherFindingRow: View {
    let finding: FindingPresentation
    let wasTested: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(finding.title)
            } icon: {
                Image(systemName: wasTested ? "xmark.circle" : "questionmark.circle")
            }
            .font(.subheadline)
            if wasTested {
                Text("Checked, and the data does not show it.")
                    .font(.footnote)
            }
            Text(finding.evidence)
                .font(.footnote)
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}
