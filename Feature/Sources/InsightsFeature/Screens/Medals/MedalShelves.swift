import Engine
import InsightsData
import Medals3D
import SwiftUI

/// Every medal, a month to a shelf, newest first.
///
/// Not a lazy grid: with shelves of different lengths that guessed its height wrongly and left a
/// blank stretch at the end. Instead more shelves are added as the end comes near.
struct MedalShelves: View {
    let medals: [Medal]

    @State private var standing: RecordMark.Standing?
    /// An exercise's template id. Nil shows them all.
    @State private var exercise: String?
    /// How many medals are laid out so far.
    @State private var limit = Self.batch

    private static let batch = 60

    private static let standings: [Option<RecordMark.Standing?>] =
        [Option(value: nil, title: "All")] + RecordMark.Standing.allCases.map { Option(value: $0, title: $0.metal) }

    var body: some View {
        let shelves = Shelf.all(from: medals.filter(isShown))
        let shown = Shelf.first(limit, of: shelves)
        PageSection {
            HStack {
                Text("Medal case")
                    .foregroundStyle(Theme.label)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                OptionButton(title: "Exercise", options: exercises, selection: $exercise)
                    .lineLimit(1)
            }
            .text(.body)
            ChipPicker(options: Self.standings, selection: $standing)
            if shelves.isEmpty {
                Note("No medals like that yet.")
                    .padding(.vertical, 24)
            }
            ForEach(shown) { shelf in
                ShelfHeader(shelf: shelf)
                ShelfLayout {
                    ForEach(shelf.medals) { medal in
                        NavigationLink(value: medal.id) { MedalCell(medal: medal) }
                            .buttonStyle(.plain)
                    }
                }
            }
            if shown.reduce(0, { $0 + $1.medals.count }) < shelves.reduce(0, { $0 + $1.medals.count }) {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                        if isVisible { limit += Self.batch }
                    }
                    // Seen again after each batch, not only the first time.
                    .id(limit)
            }
        }
        .onChange(of: standing) { limit = Self.batch }
        .onChange(of: exercise) { limit = Self.batch }
    }

    private func isShown(_ medal: Medal) -> Bool {
        (standing == nil || medal.mark.standing == standing) && (exercise == nil || medal.id.templateID == exercise)
    }

    private var exercises: [Option<String?>] {
        let names = Dictionary(medals.map { ($0.id.templateID, $0.exercise) }) { first, _ in first }
        return [Option(value: nil, title: "All exercises")]
            + names.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
            .map { Option(value: $0.key, title: "\($0.value)") }
    }
}

struct Shelf: Identifiable {
    /// The first instant of the month.
    let id: Date
    var medals: [Medal]
    /// How many medals the month has, which can be more than are laid out.
    let count: Int

    /// Newest month first, keeping the order of the medals.
    static func all(from medals: [Medal], calendar: Calendar = .current) -> [Shelf] {
        Dictionary(grouping: medals) { calendar.dateInterval(of: .month, for: $0.mark.date)?.start ?? $0.mark.date }
            .map { Shelf(id: $0.key, medals: $0.value, count: $0.value.count) }
            .sorted { $0.id > $1.id }
    }

    /// Whole shelves until `limit` medals are reached, cutting the last one short if need be.
    static func first(_ limit: Int, of shelves: [Shelf]) -> [Shelf] {
        var left = limit
        var result: [Shelf] = []
        for var shelf in shelves where left > 0 {
            shelf.medals = Array(shelf.medals.prefix(left))
            left -= shelf.medals.count
            result.append(shelf)
        }
        return result
    }
}

/// As many equal columns as fit, each row as tall as its tallest medal.
private struct ShelfLayout: Layout {
    private let minimumWidth: CGFloat = 100
    private let spacing: CGFloat = 12
    private let rowSpacing: CGFloat = 20

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minimumWidth * 3 + spacing * 2
        return CGSize(width: width, height: frames(width: width, subviews: subviews).last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: nil)
            )
        }
    }

    /// Every medal in a row gets the height of the row, so the last frame ends where the shelf does.
    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        guard width.isFinite, width > 0 else { return [] }
        let columns = max(1, Int((width + spacing) / (minimumWidth + spacing)))
        let columnWidth = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height }
        var frames: [CGRect] = []
        var y: CGFloat = 0
        for start in stride(from: 0, to: subviews.count, by: columns) {
            let row = start..<min(start + columns, subviews.count)
            let height = heights[row].max() ?? 0
            for index in row {
                let x = CGFloat(index - start) * (columnWidth + spacing)
                frames.append(CGRect(x: x, y: y, width: columnWidth, height: height))
            }
            y += height + rowSpacing
        }
        return frames
    }
}

private struct ShelfHeader: View {
    let shelf: Shelf

    var body: some View {
        HStack {
            Text(shelf.id, format: .dateTime.month(.wide).year())
                .text(.heading)
            Spacer(minLength: 8)
            Text("^[\(shelf.count) medal](inflect: true)")
                .text(.detail)
                .foregroundStyle(Theme.label)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct MedalCell: View {
    let medal: Medal

    var body: some View {
        let shown = MedalPresentation(medal)
        VStack(spacing: 6) {
            MedalPicture(design: shown.design, side: 96)
                .shadow(color: .black.opacity(0.22), radius: 5, y: 4)
            VStack(spacing: 1) {
                Text(MedalPresentation.shortName(medal.exercise))
                    .text(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(2)
                Text(shown.value)
                    .text(.caption)
                    .foregroundStyle(Theme.accent)
                Text(medal.mark.kind.name)
                    .text(.micro)
                    .foregroundStyle(Theme.label)
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spoken)
        .accessibilityAddTraits(.isButton)
    }
}
