import Charts
import Engine
import SwiftUI

// One line chart and one bar chart, used everywhere. A single blue for data, grey for
// everything that is not data, thin marks, and a reference line that names itself.

struct SeriesPoint: Identifiable, Equatable {
    let date: Date
    let value: Double

    var id: Date { date }

    /// The point closest in time to `date`.
    static func nearest(to date: Date, in points: [SeriesPoint]) -> SeriesPoint? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

/// A dashed horizontal line with its own label: a usual value, or an earlier best.
struct ReferenceLine: Equatable {
    let value: Double
    let label: String
}

/// A value over time. Drag across it to pick a point; the owner shows the reading.
struct LineChartView: View {
    let points: [SeriesPoint]
    /// A range drawn as a wash behind the line, such as a usual range.
    var band: ClosedRange<Double>?
    /// A stretch of time drawn as a wash, such as the weeks being judged.
    var window: ClosedRange<Date>?
    var reference: ReferenceLine?
    /// False for dense daily data, where only the latest point gets a dot.
    var marksEveryPoint = true
    /// How a value reads on the axis, with its unit: "12 reps".
    var yLabel: (Double) -> String = ChartAxis.plain
    @Binding var selection: Date?

    private var picked: SeriesPoint? {
        selection.flatMap { SeriesPoint.nearest(to: $0, in: points) }
    }

    private var dotted: [SeriesPoint] {
        if marksEveryPoint { return points }
        var dots = points.last.map { [$0] } ?? []
        if let picked, picked.id != dots.first?.id { dots.append(picked) }
        return dots
    }

    var body: some View {
        Chart {
            if let window {
                RectangleMark(
                    xStart: .value("Window start", window.lowerBound), xEnd: .value("Window end", window.upperBound)
                )
                .foregroundStyle(Theme.band)
            }
            if let band, let first = points.first, let last = points.last {
                RectangleMark(
                    xStart: .value("Start", first.date), xEnd: .value("End", last.date),
                    yStart: .value("Usual low", band.lowerBound), yEnd: .value("Usual high", band.upperBound)
                )
                .foregroundStyle(Theme.band)
            }
            if let picked {
                RuleMark(x: .value("Picked", picked.date))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Theme.axis)
            }
            ForEach(points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    // Sessions are joined with a curve; nightly readings jump around, so they get straight segments.
                    .interpolationMethod(marksEveryPoint ? .monotone : .linear)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.series)
            }
            // Drawn after the line, so its label stays readable where the line runs through it.
            if let reference {
                RuleMark(y: .value("Reference", reference.value))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Theme.chartInk)
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        ReferenceLabel(text: reference.label)
                    }
            }
            ForEach(dotted) { point in
                PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .symbol { ChartDot(isPicked: point.id == picked?.id) }
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .quietAxes(yLabel: yLabel)
        .chartXSelection(value: $selection)
        .sensoryFeedback(.selection, trigger: picked?.id)
    }
}

/// Amounts per session or per week. One bar can be the point of the chart; the rest then recede.
struct BarChartView: View {
    let bars: [SeriesPoint]
    /// The bar the chart is about. Nil draws every bar alike.
    var emphasized: Date?
    /// Every bar from this date on is what the chart is about; earlier bars recede.
    var emphasizedFrom: Date?
    var reference: ReferenceLine?
    var barWidth: CGFloat = 14
    /// Time kept clear either side of the first and last bar, so neither is cut by the plot edge.
    let edgePadding: TimeInterval
    /// How a value reads on the axis, with its unit.
    var yLabel: (Double) -> String = ChartAxis.plain
    @Binding var selection: Date?

    private var picked: SeriesPoint? {
        selection.flatMap { SeriesPoint.nearest(to: $0, in: bars) }
    }

    private var domain: ClosedRange<Date> {
        let first = bars.first?.date ?? .now
        let last = bars.last?.date ?? first
        return first.addingTimeInterval(-edgePadding)...last.addingTimeInterval(edgePadding)
    }

    var body: some View {
        Chart {
            ForEach(bars) { bar in
                BarMark(x: .value("Date", bar.date), y: .value("Value", bar.value), width: .fixed(barWidth))
                    .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(color(for: bar))
            }
            if let reference {
                RuleMark(y: .value("Reference", reference.value))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Theme.chartInk)
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        ReferenceLabel(text: reference.label)
                    }
            }
        }
        .chartXScale(domain: domain)
        .quietAxes(yLabel: yLabel)
        .chartXSelection(value: $selection)
        .sensoryFeedback(.selection, trigger: picked?.id)
    }

    private func color(for bar: SeriesPoint) -> Color {
        if let picked { return bar.id == picked.id ? Theme.series : Theme.seriesMuted }
        if let emphasizedFrom { return bar.date >= emphasizedFrom ? Theme.series : Theme.seriesMuted }
        guard let emphasized else { return Theme.series }
        return bar.date == emphasized ? Theme.series : Theme.seriesMuted
    }
}

/// The name and number of a reference line, on a patch of the card colour so it stays
/// readable where the data crosses it.
private struct ReferenceLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(Theme.chartInk)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(Theme.surface.opacity(0.9), in: .rect(cornerRadius: 4))
    }
}

/// A data point: the series colour with a ring of the card colour, so it stays clear where it crosses the line.
private struct ChartDot: View {
    let isPicked: Bool

    var body: some View {
        Circle()
            .fill(Theme.series)
            .frame(width: isPicked ? 11 : 8, height: isPicked ? 11 : 8)
            .padding(2)
            .background(Theme.surface, in: .circle)
    }
}

enum ChartAxis {
    /// A bare number, for counts.
    static func plain(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

extension View {
    /// Solid hairline gridlines and small grey labels, so the data is the only loud thing.
    /// Values sit on the left with their unit, where Hevy puts them.
    fileprivate func quietAxes(yLabel: @escaping (Double) -> String) -> some View {
        self
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                        .foregroundStyle(Theme.grid)
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(yLabel(amount))
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(Theme.chartInk)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        .font(.caption2)
                        .foregroundStyle(Theme.chartInk)
                }
            }
    }
}

/// A lift's estimated one-rep max over time, small enough for a list row.
struct Sparkline: View {
    let points: [TrendPoint]

    /// The value range to draw. Never narrower than 12% of the top value, so that one
    /// slightly lower session on a flat lift does not look like a collapse.
    private var domain: ClosedRange<Double> {
        let values = points.map(\.estimate.value)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let span = max(high - low, high * 0.12)
        let middle = (high + low) / 2
        return (middle - span / 2)...(middle + span / 2)
    }

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Date", point.date), y: .value("Estimated 1RM", point.estimate.value))
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .foregroundStyle(Theme.series)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: domain)
        .chartLegend(.hidden)
        .frame(width: 72, height: 32)
        .accessibilityHidden(true)
    }
}

/// One horizontal bar of a ranked list: square where it starts, rounded where the value ends.
struct RankedBar: Shape {
    /// 0 to 1 of the available width.
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        let width = max(rect.width * min(max(fraction, 0), 1), rect.height / 2)
        return UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
            .path(in: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height))
    }
}
