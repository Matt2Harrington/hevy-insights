import Engine
import SwiftUI

// The pieces that fill a section: rows, tiles, bars and tables.

/// A list of rows with a hairline between each, and none after the last.
struct DividedRows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder let row: (Data.Element) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(data) { element in
                row(element)
                    .overlay(alignment: .bottom) {
                        if element.id != data.last?.id {
                            Theme.hairline.frame(height: 1)
                        }
                    }
            }
        }
    }
}

/// A name on the left and its value on the right: "Heaviest Weight  35 kg".
struct ValueRow: View {
    let title: LocalizedStringResource
    let value: String
    /// Smaller text under the value, such as when a record was set.
    var note: String?
    var help: LocalizedStringResource?

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            if let help {
                HelpButton(text: help)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .foregroundStyle(Theme.accent)
                if let note {
                    Text(note)
                        .text(.caption)
                        .foregroundStyle(Theme.label)
                }
            }
            .multilineTextAlignment(.trailing)
        }
        .text(.body)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

/// A row that opens something: an icon or badge, a name, a grey description and a chevron.
struct DisclosureRow<Leading: View>: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    var opens = true
    @ViewBuilder let leading: Leading

    var body: some View {
        HStack(spacing: 14) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .text(.body)
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .text(.detail)
                    .foregroundStyle(Theme.label)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if opens {
                RowChevron()
            }
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.label)
            .accessibilityHidden(true)
    }
}

/// The round picture beside an exercise. The Hevy API has no exercise pictures, so this is a
/// plain dumbbell in the place where the app shows one.
struct ExerciseBadge: View {
    var size: CGFloat = 46

    var body: some View {
        Image(systemName: "dumbbell")
            .font(.system(size: size * 0.38))
            .foregroundStyle(Theme.label)
            .frame(width: size, height: size)
            .overlay { Circle().strokeBorder(Theme.hairline) }
            .accessibilityHidden(true)
    }
}

/// A small grey name over a value, set side by side in a row: Time, Volume, Sets.
struct StatColumn: View {
    let title: LocalizedStringResource
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .text(.caption)
                .foregroundStyle(Theme.label)
            Text(value)
                .text(.body)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How a number moved, as an arrow and an amount.
struct StatChange: Equatable {
    let symbol: String
    let amount: String
    let tint: Color
}

/// A tinted tile: a name, a bold value, and how far it moved.
struct StatTile: View {
    let title: LocalizedStringResource
    let value: String
    var status: StatusStyle?
    var change: StatChange?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(title)
                    .text(.detail)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let status {
                    Spacer(minLength: 4)
                    Image(systemName: status.symbol)
                        .foregroundStyle(status.tint)
                        .imageScale(.small)
                }
            }
            Text(value)
                .text(.heading)
                .contentTransition(.numericText())
            if let change {
                HStack(spacing: 3) {
                    Image(systemName: change.symbol)
                        .imageScale(.small)
                    Text(change.amount)
                }
                .text(.caption)
                .foregroundStyle(change.tint)
            }
        }
        .padding(14)
        // Fills its grid cell, so tiles in a row end up the same height.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
    }
}

/// A name over a solid bar, with its value where the bar ends.
struct LabeledBar: View {
    let title: LocalizedStringResource
    /// Bold text beside the name.
    var amount: String?
    /// 0 to 1, against the longest bar in the group.
    let fraction: Double
    let value: String
    /// Room kept for the value, so equal fractions draw equal bars whatever the text beside them.
    @ScaledMetric(relativeTo: .subheadline) private var valueWidth: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .text(.body)
                if let amount {
                    Text(amount)
                        .text(.bodyStrong)
                }
            }
            BarRow(fraction: fraction, valueWidth: valueWidth) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                Text(value)
                    .text(.detail)
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Places a bar, then its value straight after it.
private struct BarRow: Layout {
    let fraction: Double
    let valueWidth: CGFloat
    private let gap: CGFloat = 8
    private let barHeight: CGFloat = 18

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let text = subviews[1].sizeThatFits(.unspecified)
        return CGSize(width: proposal.width ?? 240, height: max(barHeight, text.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let longest = max(bounds.width - valueWidth - gap, 0)
        let width = max(longest * min(max(fraction, 0), 1), 4)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: width, height: barHeight)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + width + gap, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: bounds.width - width - gap, height: nil)
        )
    }
}

/// The last seven days as cells, with a filled circle on each day trained.
struct DayStrip: View {
    let days: [Day]

    struct Day: Identifiable {
        let date: Date
        let isMarked: Bool

        var id: Date { date }
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    Text(day.date, format: .dateTime.weekday(.narrow))
                        .text(.micro)
                        .foregroundStyle(Theme.label)
                    Text(day.date, format: .dateTime.day())
                        .text(.detail)
                        .foregroundStyle(day.isMarked ? Color.white : Theme.label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: 32, height: 32)
                        .background(day.isMarked ? Theme.accent : .clear, in: .circle)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Theme.fill, in: .rect(cornerRadius: Theme.corner))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide).day().month()))
                .accessibilityValue(day.isMarked ? Text("Trained") : Text("No workout"))
            }
        }
    }
}

/// Sets as Hevy lists them: a numbered first column, grey column names, every second row tinted.
struct SetTable: View {
    struct Cell {
        enum Tone { case plain, strong, changed, quiet }

        let text: String
        var tone = Tone.plain
    }

    struct Row: Identifiable {
        /// Position in the table.
        let id: Int
        let marker: SetMarker
        let cells: [Cell]
    }

    let columns: [LocalizedStringResource]
    let rows: [Row]
    /// Leading for one wide column of text, centred for several narrow ones.
    var alignment = Alignment.leading

    @ScaledMetric(relativeTo: .callout) private var markerWidth: CGFloat = 44

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Set")
                    .frame(width: markerWidth)
                ForEach(columns.indices, id: \.self) { index in
                    Text(columns[index])
                        .frame(maxWidth: .infinity, alignment: alignment)
                }
            }
            .text(.caption)
            .textCase(.uppercase)
            .foregroundStyle(Theme.label)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 8)
            .accessibilityHidden(true)
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    Text(row.marker.text)
                        .text(.bodyStrong)
                        .foregroundStyle(row.marker.tint)
                        .frame(width: markerWidth)
                        .accessibilityLabel(Text(row.marker.name))
                    ForEach(row.cells.indices, id: \.self) { index in
                        SetCell(cell: row.cells[index])
                            .frame(maxWidth: .infinity, alignment: alignment)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 13)
                .background {
                    RoundedRectangle(cornerRadius: Theme.corner)
                        .fill(row.id.isMultiple(of: 2) ? .clear : Theme.fill)
                        .padding(.horizontal, 6)
                }
                .accessibilityElement(children: .combine)
            }
        }
        // The tint of a row reaches a little past the text of the section on both sides.
        .padding(.horizontal, -Theme.margin)
    }
}

private struct SetCell: View {
    let cell: SetTable.Cell

    var body: some View {
        Text(cell.text)
            .text(cell.tone == .plain || cell.tone == .quiet ? .body : .bodyStrong)
            .monospacedDigit()
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var tint: Color {
        switch cell.tone {
        case .plain, .strong: Theme.ink
        case .changed: Theme.accent
        case .quiet: Theme.label
        }
    }
}

/// A status as an icon in its colour next to plain text. Colour never carries it alone.
struct StatusLabel: View {
    let status: StatusStyle
    let text: LocalizedStringResource

    var body: some View {
        // A plain row, not a Label: a Label leaves a wide gap after the icon and wraps its title early.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: status.symbol)
                .foregroundStyle(status.tint)
                .accessibilityHidden(true)
            Text(text)
        }
    }
}

/// Three dots, lit from the left, with the level spelled out next to them.
struct ConfidenceBadge: View {
    let confidence: Confidence

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Confidence.allCases, id: \.self) { step in
                    Circle()
                        .fill(step <= confidence ? Theme.accent : Theme.barMuted)
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            Text(confidence.label)
                .text(.caption)
                .foregroundStyle(Theme.label)
        }
    }
}

/// Grey explanatory text.
struct Note: View {
    let text: LocalizedStringResource

    init(_ text: LocalizedStringResource) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .text(.detail)
            .foregroundStyle(Theme.label)
            .fixedSize(horizontal: false, vertical: true)
    }
}
