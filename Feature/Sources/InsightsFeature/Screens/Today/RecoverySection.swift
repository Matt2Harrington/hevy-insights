import Engine
import SwiftUI

/// Sleep, heart rate variability and resting heart rate by night, against the usual range.
struct RecoverySection: View {
    let trends: [RecoveryTrend]
    let drivers: [DailyCallResult.Driver]
    let hasAccess: Bool

    @State private var metric = DailyCallResult.Input.sleep
    @State private var selectedDate: Date?

    var body: some View {
        PageSection(
            title: "Recovery",
            help: "Each night against your own last 4 weeks. The shaded range is one standard deviation either side of your average."
        ) {
            if let trend = trends.first(where: { $0.input == metric }) ?? trends.first {
                RecoveryChart(
                    trend: trend, driver: drivers.first { $0.input == trend.input }, selectedDate: $selectedDate
                )
                ChipPicker(
                    options: trends.map { Option(value: $0.input, title: $0.input.name) },
                    selection: $metric
                )
                if trend.baseline == nil {
                    Note("Not enough days yet to show a usual range. 14 are needed.")
                }
            } else {
                Note(
                    hasAccess
                        ? "Apple Health returned no sleep, heart rate variability or resting heart rate for the last 5 weeks. The call above uses training load alone."
                        : "No recovery data yet. Allow Apple Health in the Sources tab to add sleep, heart rate variability and resting heart rate to the call."
                )
            }
        }
        .onChange(of: metric) { selectedDate = nil }
    }
}

private struct RecoveryChart: View {
    let trend: RecoveryTrend
    let driver: DailyCallResult.Driver?
    @Binding var selectedDate: Date?

    var body: some View {
        let points = trend.points.map { SeriesPoint(date: $0.date, value: $0.value) }
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: points) }
        VStack(alignment: .leading, spacing: 8) {
            if let shown = picked ?? points.last {
                ChartHeading(
                    value: trend.input.formatted(shown.value),
                    caption: picked == nil && trend.lastNight != nil
                        ? Text("Last night") : Text(shown.date, format: .dateTime.day().month(.abbreviated))
                )
            }
            DriverComparison(driver: driver)
                .opacity(picked == nil ? 1 : 0)
            LineChartView(
                points: points,
                band: trend.baseline.map { ($0.mean - $0.spread)...($0.mean + $0.spread) },
                reference: trend.baseline.map {
                    ReferenceLine(value: $0.mean, label: String(localized: "Usual \(trend.input.formatted($0.mean))"))
                },
                marksEveryPoint: false,
                yLabel: { trend.input.axisLabel($0) },
                selection: $selectedDate
            )
            .frame(height: 170)
            .padding(.top, 6)
            .animation(.smooth(duration: 0.3), value: trend.input)
        }
    }
}

/// How the latest reading compares, under a chart's heading. Hidden, not removed, while a point
/// is picked, so the chart under the finger does not move.
struct DriverComparison: View {
    let driver: DailyCallResult.Driver?

    var body: some View {
        if let driver {
            let shown = DriverPresentation(driver)
            StatusLabel(status: shown.lean, text: shown.comparison)
                .text(.detail)
        }
    }
}
