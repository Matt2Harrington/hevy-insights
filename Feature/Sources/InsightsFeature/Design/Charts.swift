import Charts
import Engine
import SwiftUI

// One line chart and one bar chart, used everywhere and drawn as Hevy draws them: straight blue
// segments with small dots, blue bars with grey ones for context, values with their unit on the
// left. A single blue for data and grey for everything else.

struct SeriesPoint: Identifiable, Equatable {
    let date: Date
    let value: Double

    var id: Date { date }

    /// The point closest in time to `date`.
    static func nearest(to date: Date, in points: [SeriesPoint]) -> SeriesPoint? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

/// The line over a chart: a bold value with what it is beside it in blue, and room on the right
/// for the button that changes the range.
struct ChartHeading<Trailing: View>: View {
    let value: String
    let caption: Text
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // The two stack when they do not fit on one line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    number
                    context
                }
                VStack(alignment: .leading, spacing: 2) {
                    number
                    context
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            trailing
        }
    }

    private var number: some View {
        Text(value)
            .text(.heading)
            .contentTransition(.numericText())
            .fixedSize()
    }

    private var context: some View {
        caption
            .text(.body)
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
    }
}

extension ChartHeading where Trailing == EmptyView {
    init(value: String, caption: Text) {
        self.init(value: value, caption: caption) { EmptyView() }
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
    var xLabel: (Date) -> String = ChartAxis.day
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
                .foregroundStyle(Theme.wash)
            }
            if let band, let first = points.first, let last = points.last {
                RectangleMark(
                    xStart: .value("Start", first.date), xEnd: .value("End", last.date),
                    yStart: .value("Usual low", band.lowerBound), yEnd: .value("Usual high", band.upperBound)
                )
                .foregroundStyle(Theme.wash)
            }
            if let picked {
                RuleMark(x: .value("Picked", picked.date))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Theme.label)
            }
            ForEach(points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.accent)
            }
            // Drawn after the line, so its label stays readable where the line runs through it.
            if let reference {
                RuleMark(y: .value("Reference", reference.value))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Theme.label)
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
        .quietAxes(yLabel: yLabel, xLabel: xLabel)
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
    var xLabel: (Date) -> String = ChartAxis.day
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
                    .clipShape(.rect(topLeadingRadius: 2, topTrailingRadius: 2))
                    .foregroundStyle(color(for: bar))
            }
            if let reference {
                RuleMark(y: .value("Reference", reference.value))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Theme.label)
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        ReferenceLabel(text: reference.label)
                    }
            }
        }
        .chartXScale(domain: domain)
        .quietAxes(yLabel: yLabel, xLabel: xLabel)
        .chartXSelection(value: $selection)
        .sensoryFeedback(.selection, trigger: picked?.id)
    }

    private func color(for bar: SeriesPoint) -> Color {
        if let picked { return bar.id == picked.id ? Theme.accent : Theme.barMuted }
        if let emphasizedFrom { return bar.date >= emphasizedFrom ? Theme.accent : Theme.barMuted }
        guard let emphasized else { return Theme.accent }
        return bar.date == emphasized ? Theme.accent : Theme.barMuted
    }
}

struct ScatterPoint: Identifiable, Equatable {
    let id: Date
    let x: Double
    let y: Double

    /// The point closest to a place on the chart. Each axis is measured against the spread of the
    /// points along it, so the two count alike whatever their units.
    static func nearest(toX x: Double, y: Double, in points: [ScatterPoint]) -> ScatterPoint? {
        func spread(_ values: [Double]) -> Double {
            max((values.max() ?? 0) - (values.min() ?? 0), .leastNonzeroMagnitude)
        }
        let (width, height) = (spread(points.map(\.x)), spread(points.map(\.y)))
        func distance(_ point: ScatterPoint) -> Double { hypot((point.x - x) / width, (point.y - y) / height) }
        return points.min { distance($0) < distance($1) }
    }
}

/// One measurement against another, a dot per day. Drag to pick the day nearest the finger; the
/// owner shows the reading.
struct ScatterChartView: View {
    /// The average height of the dots on one side of the chart, drawn as a dashed line.
    struct Level: Identifiable, Equatable {
        /// Which side, counted from the left.
        let id: Int
        let from: Double
        let to: Double
        let value: Double
    }

    let points: [ScatterPoint]
    var levels: [Level] = []
    var yLabel: (Double) -> String = ChartAxis.plain
    var xLabel: (Double) -> String = ChartAxis.plain
    @Binding var picked: ScatterPoint?

    @State private var touchX: Double?
    @State private var touchY: Double?

    var body: some View {
        Chart {
            // Behind the dots and unlabelled, so no day is covered. The owner says what they are.
            ForEach(levels) { level in
                RuleMark(xStart: .value("From", level.from), xEnd: .value("To", level.to), y: .value("Average", level.value))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Theme.label)
            }
            ForEach(points) { point in
                PointMark(x: .value("Before", point.x), y: .value("After", point.y))
                    .symbol { ScatterDot(isPicked: point == picked, isDimmed: picked != nil && point != picked) }
            }
        }
        // The padding keeps dots at either end clear of the edges.
        .chartXScale(domain: .automatic(includesZero: false), range: .plotDimension(padding: 12))
        .chartYScale(domain: .automatic(includesZero: false), range: .plotDimension(padding: 8))
        .quietAxes(yLabel: yLabel, xLabel: xLabel)
        .chartXSelection(value: $touchX)
        .chartYSelection(value: $touchY)
        .onChange(of: [touchX, touchY]) {
            picked = if let touchX, let touchY { ScatterPoint.nearest(toX: touchX, y: touchY, in: points) } else { nil }
        }
        .sensoryFeedback(.selection, trigger: picked?.id)
    }
}

/// Slightly see-through, so days that land on each other show as a darker dot.
private struct ScatterDot: View {
    let isPicked: Bool
    let isDimmed: Bool

    var body: some View {
        Circle()
            .fill(Theme.accent.opacity(isPicked ? 1 : isDimmed ? 0.25 : 0.65))
            .frame(width: isPicked ? 12 : 8, height: isPicked ? 12 : 8)
            .padding(isPicked ? 2 : 0)
            .background(isPicked ? Theme.page : .clear, in: .circle)
    }
}

/// The name and number of a reference line, on a patch of the page colour so it stays
/// readable where the data crosses it.
private struct ReferenceLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .text(.micro)
            .foregroundStyle(Theme.label)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(Theme.page.opacity(0.9), in: .rect(cornerRadius: 4))
    }
}

/// A data point: the series colour with a ring of the page colour, so it stays clear where it crosses the line.
private struct ChartDot: View {
    let isPicked: Bool

    var body: some View {
        Circle()
            .fill(Theme.accent)
            .frame(width: isPicked ? 11 : 6, height: isPicked ? 11 : 6)
            .padding(isPicked ? 2 : 0)
            .background(Theme.page, in: .circle)
    }
}

enum ChartAxis {
    /// A bare number, for counts.
    static func plain(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    static func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated))
    }

    /// For charts over several years, where a day and month would repeat.
    static func monthAndYear(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).year())
    }
}

extension View {
    /// Solid hairline gridlines and small grey labels, so the data is the only loud thing.
    /// Values sit on the left with their unit, where Hevy puts them.
    fileprivate func quietAxes<X: Plottable>(
        yLabel: @escaping (Double) -> String, xLabel: @escaping (X) -> String
    ) -> some View {
        self
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                        .foregroundStyle(Theme.hairline)
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            AxisText(text: Text(yLabel(amount)))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel {
                        if let position = value.as(X.self) {
                            AxisText(text: Text(xLabel(position)))
                        }
                    }
                }
            }
            .chartPlotStyle { plot in
                plot.overlay(alignment: .leading) { Theme.hairline.frame(width: 1) }
            }
    }
}

private struct AxisText: View {
    let text: Text

    var body: some View {
        text
            .text(.micro)
            .foregroundStyle(Theme.label)
            .fixedSize()
    }
}

extension [TrendPoint] {
    /// The value range to draw. Never narrower than 12% of the top value, so that one
    /// slightly lower session on a flat lift does not look like a collapse.
    fileprivate var steadyDomain: ClosedRange<Double> {
        let values = map(\.estimate.value)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let span = Swift.max(high - low, high * 0.12)
        let middle = (high + low) / 2
        return (middle - span / 2)...(middle + span / 2)
    }
}

/// A lift's estimated one-rep max on a card: the line, the weeks being judged, and the best before
/// them. No axes and nothing to touch, so that a swipe across it moves the cards.
struct TrendStrip: View {
    let points: [TrendPoint]
    let start: Date
    let window: ClosedRange<Date>
    let best: Double

    var body: some View {
        let shown = points.filter { $0.date >= start }
        Chart {
            RectangleMark(xStart: .value("Window start", window.lowerBound), xEnd: .value("Window end", window.upperBound))
                .foregroundStyle(Theme.wash)
            RuleMark(y: .value("Best before", best))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(Theme.label)
            ForEach(shown) { point in
                LineMark(x: .value("Date", point.date), y: .value("Estimated 1RM", point.estimate.value))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.accent)
                PointMark(x: .value("Date", point.date), y: .value("Estimated 1RM", point.estimate.value))
                    .symbolSize(18)
                    .foregroundStyle(Theme.accent)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: start...window.upperBound)
        .chartYScale(domain: shown.steadyDomain)
        .chartLegend(.hidden)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A lift's estimated one-rep max over time, small enough for a list row.
struct Sparkline: View {
    let points: [TrendPoint]

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Date", point.date), y: .value("Estimated 1RM", point.estimate.value))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .foregroundStyle(Theme.accent)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: points.steadyDomain)
        .chartLegend(.hidden)
        .frame(width: 56, height: 28)
        .accessibilityHidden(true)
    }
}
