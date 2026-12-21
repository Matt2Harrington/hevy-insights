import Engine
import HevyKit
import SwiftUI

private enum LiftMetric: Hashable {
    case estimate, heaviest, bestSet, sessionVolume, sessionsPerWeek
}

private enum ChartRange: Hashable {
    case threeMonths, year, all

    var days: Double? {
        switch self {
        case .threeMonths: 91
        case .year: 365
        case .all: nil
        }
    }
}

/// The lift's name and muscles, whether it is moving, and one chart with a row of pills under
/// it to choose what it plots.
struct LiftChartSection: View {
    let lift: LiftReport
    let presentation: LiftPresentation
    let openAnalysis: () -> Void

    @State private var metric = LiftMetric.estimate
    @State private var range = ChartRange.threeMonths
    @State private var selectedDate: Date?

    private static let metrics = [
        Option(value: LiftMetric.estimate, title: "One Rep Max"),
        Option(value: LiftMetric.heaviest, title: "Heaviest Weight"),
        Option(value: LiftMetric.bestSet, title: "Best Set Volume"),
        Option(value: LiftMetric.sessionVolume, title: "Session Volume"),
        Option(value: LiftMetric.sessionsPerWeek, title: "Sessions a Week"),
    ]
    private static let ranges = [
        Option(value: ChartRange.threeMonths, title: "Last 3 months"),
        Option(value: ChartRange.year, title: "Year"),
        Option(value: ChartRange.all, title: "All time"),
    ]

    var body: some View {
        let points = self.points
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: points) }
        PageSection {
            LiftHeading(name: lift.name, primary: lift.primaryMuscle, secondary: lift.secondaryMuscles)
            Button(action: openAnalysis) {
                HStack {
                    StatusLabel(status: presentation.status, text: presentation.headline)
                        .text(.detail)
                    Spacer(minLength: 8)
                    RowChevron()
                }
                .padding(12)
                .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the analysis")
            ChartHeading(
                value: (picked ?? points.last).map(value) ?? "–",
                caption: (picked ?? points.last).map { caption(for: $0, isLatest: picked == nil) } ?? Text("Nothing in this range")
            ) {
                if metric != .sessionsPerWeek {
                    OptionButton(title: "Range", options: Self.ranges, selection: $range)
                }
            }
            chart(points)
                .frame(height: 190)
            ChipPicker(options: Self.metrics, selection: $metric)
            Text(footnote)
                .text(.caption)
                .foregroundStyle(Theme.label)
        }
        .onChange(of: metric) { selectedDate = nil }
        .onChange(of: range) { selectedDate = nil }
    }

    @ViewBuilder
    private func chart(_ points: [SeriesPoint]) -> some View {
        if metric == .sessionsPerWeek {
            BarChartView(bars: points, barWidth: 16, edgePadding: 3.5 * 86_400, selection: $selectedDate)
        } else {
            LineChartView(
                points: points,
                window: metric == .estimate ? lift.assessment.evidence.map { $0.windowStart...lift.assessedAt } : nil,
                reference: metric == .estimate ? earlierBest : nil,
                yLabel: Format.displayWeight,
                selection: $selectedDate
            )
        }
    }

    /// The selected measure as chart points, in the unit weights are displayed in.
    private var points: [SeriesPoint] {
        let all: [SeriesPoint] =
            switch metric {
            case .estimate:
                lift.trend.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.estimate.value)) }
            case .heaviest:
                lift.sessionVolumes.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.heaviestKg)) }
            case .bestSet:
                lift.sessionVolumes.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.bestSetKg)) }
            case .sessionVolume:
                lift.sessionVolumes.map { SeriesPoint(date: $0.date, value: Format.weightValue($0.tonnageKg)) }
            case .sessionsPerWeek:
                lift.weeks.map { SeriesPoint(date: $0.end, value: Double($0.sessions)) }
            }
        guard metric != .sessionsPerWeek, let days = range.days else { return all }
        let start = lift.assessedAt.addingTimeInterval(-days * 86_400)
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
        metric == .sessionsPerWeek
            ? Format.inflected("^[\(Int(point.value)) session](inflect: true)") : Format.displayWeight(point.value)
    }

    private func caption(for point: SeriesPoint, isLatest: Bool) -> Text {
        let date = Text(point.date, format: .dateTime.day().month(.abbreviated))
        guard metric == .sessionsPerWeek else { return date }
        return isLatest ? Text("Last 7 days") : Text("Week to \(date)")
    }

    private var footnote: LocalizedStringResource {
        switch metric {
        case .estimate:
            lift.assessment.evidence == nil
                ? "Estimated from each session's best set of 12 reps or fewer."
                : "Estimated from each session's best set. Shaded: the \(lift.windowDays / 7) weeks being judged. Dashed: the best in the \(lift.baselineDays / 7) weeks before."
        case .heaviest: "The heaviest working set of each session."
        case .bestSet: "The most weight × reps in one set of each session."
        case .sessionVolume: "Weight × reps across working sets. Warm-ups are left out."
        case .sessionsPerWeek: "Sessions of this lift in each of the last 12 weeks, counted back from today."
        }
    }
}

private struct LiftHeading: View {
    let name: String
    let primary: MuscleGroup?
    let secondary: [MuscleGroup]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .text(.title)
                .accessibilityAddTraits(.isHeader)
            Group {
                if let primary {
                    Text("Primary: \(String(localized: primary.name))")
                }
                if !secondary.isEmpty {
                    Text("Secondary: \(secondary.map { String(localized: $0.name) }.joined(separator: ", "))")
                }
            }
            .text(.detail)
            .foregroundStyle(Theme.label)
        }
    }
}
