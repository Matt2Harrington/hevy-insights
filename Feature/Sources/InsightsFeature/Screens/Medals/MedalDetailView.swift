import Engine
import InsightsData
import Medals3D
import SwiftUI

/// One medal, live, with the workout that earned it and how the record has grown.
struct MedalDetailView: View {
    let medal: Medal
    /// Every medal for the same record of the same exercise, oldest first.
    let line: [Medal]
    let isDemo: Bool

    private static let showcaseHeight: CGFloat = 420

    var body: some View {
        Page(glow: medal.mark.standing.glow) {
            MedalShowcase(medal: medal, height: Self.showcaseHeight)
            BalancedColumns {
                MedalFactsSection(medal: medal, isDemo: isDemo)
                RecordGrowthSection(medal: medal, line: line)
            }
        }
        .title(Text(MedalPresentation.shortName(medal.exercise)), after: Self.showcaseHeight)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { MedalShareButton(medal: medal, isDemo: isDemo) }
        }
    }
}

private struct MedalFactsSection: View {
    let medal: Medal
    let isDemo: Bool

    var body: some View {
        let shown = MedalPresentation(medal)
        PageSection(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(medal.exercise)
                    .text(.title)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                // Not in the bar as elsewhere, where it would sit on the ribbon.
                if isDemo { DemoBadge() }
            }
            Text(shown.standing)
                .text(.detail)
                .foregroundStyle(Theme.label)
            VStack(spacing: 0) {
                DividedRows(data: rows(shown)) { row in
                    ValueRow(title: row.title, value: row.value, note: row.note, help: row.help)
                }
            }
            .padding(.bottom, -10)
        }
    }

    private struct Row: Identifiable {
        let id: Int
        let title: LocalizedStringResource
        let value: String
        var note: String?
        var help: LocalizedStringResource?
    }

    private func rows(_ shown: MedalPresentation) -> [Row] {
        let mark = medal.mark
        var rows = [
            Row(
                id: 0, title: mark.kind.name, value: shown.value,
                help: mark.kind == .bestOneRepMax ? "An estimate from the set below, using sets of 12 reps or fewer." : nil
            ),
            Row(id: 1, title: "Beat", value: mark.kind.formatted(mark.previous), note: shown.gain),
        ]
        if let set = shown.set { rows.append(Row(id: 2, title: "Set", value: set)) }
        rows.append(Row(id: 3, title: "Workout", value: medal.workoutTitle, note: Format.day(mark.date)))
        return rows
    }
}

/// The record each time it was beaten, starting from the first mark.
private struct RecordGrowthSection: View {
    let medal: Medal
    let line: [Medal]

    @State private var selectedDate: Date?

    var body: some View {
        let kind = medal.mark.kind
        let points = line.map { SeriesPoint(date: $0.mark.date, value: kind.charted($0.mark.value)) }
        let shown = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: points) }
            ?? SeriesPoint(date: medal.mark.date, value: kind.charted(medal.mark.value))
        let isLong = Self.days(from: points.first, to: points.last) > 300
        // One point is not a line.
        if points.count > 1 {
            PageSection(title: "How this record has grown", spacing: 8) {
                ChartHeading(value: kind.axisLabel(shown.value), caption: Text(Format.day(shown.date)))
                    .padding(.top, 6)
                LineChartView(
                    points: points, yLabel: { kind.axisLabel($0) },
                    xLabel: { isLong ? ChartAxis.monthAndYear($0) : ChartAxis.day($0) },
                    selection: $selectedDate
                )
                .frame(height: 190)
                Note("^[\(points.count) medal](inflect: true) for this record so far.")
                    .padding(.top, 4)
            }
        }
    }
}

extension RecordGrowthSection {
    fileprivate static func days(from first: SeriesPoint?, to last: SeriesPoint?) -> Double {
        guard let first, let last else { return 0 }
        return last.date.timeIntervalSince(first.date) / 86_400
    }
}

// MARK: Sharing

/// Shares a picture of the medal. Nothing is sent anywhere until the person picks where.
private struct MedalShareButton: View {
    let medal: Medal
    let isDemo: Bool

    @State private var card: Image?

    var body: some View {
        Group {
            if let card {
                ShareLink(item: card, preview: SharePreview(Text(medal.exercise), image: card))
            } else {
                // Holds the button's place until the picture is ready.
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(Theme.label)
                    .accessibilityHidden(true)
            }
        }
        .task(id: medal.id) {
            let design = MedalPresentation(medal).design
            guard let picture = await MedalPhotographer.shared.photograph(design, side: 840) else { return }
            let renderer = ImageRenderer(content: MedalCard(medal: medal, isDemo: isDemo, picture: Image(uiImage: picture)))
            renderer.scale = 3
            card = renderer.uiImage.map(Image.init(uiImage:))
        }
    }
}

/// What gets shared: the medal on the case lining with its name and number.
private struct MedalCard: View {
    let medal: Medal
    let isDemo: Bool
    let picture: Image

    var body: some View {
        let shown = MedalPresentation(medal)
        VStack(spacing: 18) {
            picture
                .resizable()
                .frame(width: 270, height: 270)
                .shadow(color: .black.opacity(0.5), radius: 12, y: 10)
            VStack(spacing: 4) {
                Text(medal.exercise)
                    .text(.title)
                Text("\(String(localized: medal.mark.kind.name)), \(shown.value)")
                    .text(.body)
                Text(Format.day(medal.mark.date))
                    .text(.detail)
                    .opacity(0.65)
                if isDemo {
                    Text("Demo data")
                        .text(.caption)
                        .opacity(0.65)
                }
            }
            .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: 360, height: 450)
        .background(CaseLining())
    }
}
