import Engine
import SwiftUI

/// Working sets a week, with the last 7 days standing out against the weeks before.
struct LoadSection: View {
    let weeks: [WeekVolume]
    let usual: UsualWeek?
    let driver: DailyCallResult.Driver?
    let isForPlannedMuscles: Bool

    @State private var selectedDate: Date?

    var body: some View {
        let bars = weeks.map { SeriesPoint(date: $0.end, value: Double($0.sets)) }
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: bars) }
        PageSection(
            title: "Training load",
            help: isForPlannedMuscles
                ? "Working sets a week for the muscles in today's session. Weeks are counted back from today. Warm-ups are left out."
                : "Working sets a week across all training. Weeks are counted back from today. Warm-ups are left out.",
            spacing: 8
        ) {
            if let shown = picked ?? bars.last {
                ChartHeading(
                    value: Format.inflected("^[\(Int(shown.value)) set](inflect: true)"),
                    caption: picked == nil
                        ? Text("Last 7 days") : Text("Week to \(shown.date, format: .dateTime.day().month(.abbreviated))")
                )
                .padding(.top, 6)
            }
            DriverComparison(driver: driver)
                .opacity(picked == nil ? 1 : 0)
            BarChartView(
                bars: bars,
                emphasized: bars.last?.date,
                reference: usual.map {
                    ReferenceLine(value: $0.sets, label: String(localized: "Usual \(Format.decimal($0.sets))"))
                },
                barWidth: 16,
                edgePadding: 3.5 * 86_400,
                selection: $selectedDate
            )
            .frame(height: 170)
            .padding(.top, 6)
            if usual == nil {
                Note("Not enough earlier weeks yet to know what a usual week is.")
            }
        }
    }
}
