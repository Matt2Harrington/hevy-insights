import Engine
import SwiftUI

/// Logged food: one nutrient charted by day, and how the week's energy splits into macros.
struct NutritionSection: View {
    /// Nil when nothing was logged in the last five weeks.
    let summary: NutritionSummary?

    @State private var nutrient = Nutrient.energy
    @State private var selectedDate: Date?

    var body: some View {
        PageSection(
            title: "Nutrition",
            help: "What you logged each day, against your own weeks before. Today is left out until the day is over, and days that look partly logged are skipped. A food log is an estimate."
        ) {
            if let summary {
                NutritionChart(
                    trend: summary.trend(for: nutrient) ?? summary.trends[0], summary: summary, selectedDate: $selectedDate
                )
                ChipPicker(
                    options: summary.trends.map { Option(value: $0.nutrient, title: NutritionPresentation.name($0.nutrient)) },
                    selection: $nutrient
                )
                if summary.hasEnoughRecentDays {
                    MacroSplit(summary: summary)
                }
            } else {
                Note("No food log for the last 5 weeks. Meals logged in an app that shares with Apple Health show up here as calories, protein, carbs and fat.")
            }
        }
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
        VStack(alignment: .leading, spacing: 8) {
            if let picked {
                ChartHeading(
                    value: NutritionPresentation.value(picked.value, for: trend.nutrient),
                    caption: Text(picked.date, format: .dateTime.day().month(.abbreviated))
                )
            } else if let recent = trend.recent {
                ChartHeading(
                    value: NutritionPresentation.value(recent, for: trend.nutrient),
                    caption: Text("Daily average, 7 days")
                )
            } else {
                Note("^[\(summary.recentDaysLogged) day](inflect: true) logged in the last \(summary.recentDays). \(summary.recentDaysNeeded) are needed for an average.")
            }
            if let comparison = NutritionPresentation.comparison(trend) {
                StatusLabel(status: comparison.status, text: comparison.text)
                    .text(.detail)
                    .opacity(picked == nil ? 1 : 0)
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
            .padding(.top, 6)
            .animation(.smooth(duration: 0.3), value: trend.nutrient)
            if trend.usual == nil {
                Note("Not enough earlier days logged yet to know your usual.")
            }
        }
    }
}

/// Each macro's share of the week's energy, drawn the way Hevy draws a workout's muscle split.
private struct MacroSplit: View {
    let summary: NutritionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "Macro split", role: .heading)
            if let split = summary.split {
                let largest = max(split.protein, split.carbs, split.fat)
                bar(.protein, share: split.protein, largest: largest)
                bar(.carbs, share: split.carbs, largest: largest)
                bar(.fat, share: split.fat, largest: largest)
            }
            if let protein = summary.protein {
                ValueRow(
                    title: "Protein per kg", value: String(localized: "\(Format.decimal(protein.gramsPerKg)) g"),
                    help: "Daily protein divided by your latest body weight in Apple Health. Around \(Format.decimal(protein.suggestedPerKg)) g per kg is commonly suggested for strength training."
                )
                .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
                .padding(.bottom, -14)
            }
        }
        .padding(.top, 4)
    }

    private func bar(_ nutrient: Nutrient, share: Double, largest: Double) -> LabeledBar {
        LabeledBar(
            title: NutritionPresentation.name(nutrient),
            amount: summary.trend(for: nutrient)?.recent.map { Format.grams($0) },
            fraction: largest > 0 ? share / largest : 0,
            value: Format.percent(share)
        )
    }
}
