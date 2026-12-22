import Engine
import InsightsData
import SwiftUI

/// How many medals of each metal, what the metals mean, and how they have come in over the year.
struct MedalSummarySection: View {
    let medals: [Medal]
    let now: Date

    @State private var selectedDate: Date?

    var body: some View {
        let months = Self.months(of: medals, endingAt: now)
        let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: months) }
        PageSection(
            title: "Your medals",
            help: "One medal for each record a session beat, worked out from your Hevy history. The first time you do an exercise sets the mark to beat, and matching a record does not earn a medal. Warm-ups never count."
        ) {
            VStack(spacing: 0) {
                DividedRows(data: rows) { row in
                    HStack(spacing: 12) {
                        MetalDot(standing: row.standing)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.standing.metal)
                                .text(.body)
                            Text(row.standing.name)
                                .text(.detail)
                                .foregroundStyle(Theme.label)
                        }
                        Spacer(minLength: 8)
                        Text(row.count.formatted())
                            .text(.heading)
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, -6)
            ChartHeading(
                value: Format.inflected("^[\(Int((picked?.value ?? total(months)).rounded())) medal](inflect: true)"),
                caption: picked.map { Text($0.date, format: .dateTime.month(.wide).year()) } ?? Text("Last 12 months")
            )
            .padding(.top, 6)
            BarChartView(
                bars: months, barWidth: 16, edgePadding: 15 * 86_400, xLabel: ChartAxis.month, selection: $selectedDate
            )
            .frame(height: 150)
        }
    }

    private struct Row: Identifiable {
        let standing: RecordMark.Standing
        let count: Int
        var id: RecordMark.Standing { standing }
    }

    private var rows: [Row] {
        RecordMark.Standing.allCases.map { standing in
            Row(standing: standing, count: medals.count { $0.mark.standing == standing })
        }
    }

    private func total(_ months: [SeriesPoint]) -> Double { months.reduce(0) { $0 + $1.value } }

    /// Medals in each of the last 12 calendar months, months without any included.
    static func months(of medals: [Medal], endingAt now: Date, calendar: Calendar = .current) -> [SeriesPoint] {
        guard let current = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        let starts = (0..<12).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: current) }
        let counts = Dictionary(grouping: medals) { calendar.dateInterval(of: .month, for: $0.mark.date)?.start }
        return starts.map { SeriesPoint(date: $0, value: Double(counts[$0]?.count ?? 0)) }
    }
}

/// A small round of the metal. Its name always stands beside it.
private struct MetalDot: View {
    let standing: RecordMark.Standing

    var body: some View {
        Circle()
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .strokeBorder(.black.opacity(0.12))
            .frame(width: 26, height: 26)
            .accessibilityHidden(true)
    }

    private var colors: [Color] {
        switch standing {
        case .current: [Color(light: 0xFFE08A, dark: 0xFFE08A), Color(light: 0xD59A1C, dark: 0xD59A1C)]
        case .bestOfYear: [Color(light: 0xF4F5F7, dark: 0xF4F5F7), Color(light: 0x9CA2AB, dark: 0x9CA2AB)]
        case .beaten: [Color(light: 0xD19A72, dark: 0xD19A72), Color(light: 0x7D4A2B, dark: 0x7D4A2B)]
        }
    }
}
