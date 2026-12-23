import Engine
import InsightsData
import Medals3D
import SwiftUI

/// The medals still to be earned, one for each main lift, nearest first.
struct NextMedalsSection: View {
    let medals: [NextMedal]
    let isBackingOff: Bool

    var body: some View {
        PageSection(
            title: "Next medals",
            help: "What would beat your best estimated one-rep max on each main lift: one more rep at your record weight, or a small step up in weight.",
            spacing: 4
        ) {
            if isBackingOff {
                Note("Today's call is to back off, so save the attempts for another day.")
                    .padding(.top, 4)
            }
            DividedRows(data: medals) { medal in
                NavigationLink(value: medal.id) { NextMedalRow(medal: medal) }
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct NextMedalRow: View {
    let medal: NextMedal

    var body: some View {
        let shown = NextMedalPresentation(medal)
        HStack(spacing: 14) {
            MedalPicture(design: shown.design, side: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(medal.exercise)
                    .text(.body)
                Text(shown.targets)
                    .text(.bodyStrong)
                    .foregroundStyle(Theme.accent)
                Text(shown.timing)
                    .text(.caption)
                    .foregroundStyle(Theme.label)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            RowChevron()
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// An unearned medal, live, with the sets that would earn it and the road so far.
struct NextMedalDetailView: View {
    let medal: NextMedal
    let isBackingOff: Bool
    let isDemo: Bool

    private static let showcaseHeight: CGFloat = 420

    var body: some View {
        let shown = NextMedalPresentation(medal)
        Page(glow: NextMedalPresentation.glow) {
            MedalShowcase(
                design: shown.design, glow: NextMedalPresentation.glow, label: shown.spoken, backLabel: shown.spokenBack,
                height: Self.showcaseHeight
            )
            BalancedColumns {
                NextMedalTargetsSection(medal: medal, isBackingOff: isBackingOff, isDemo: isDemo)
                RoadToMedalSection(medal: medal)
            }
        }
        .title(Text(MedalPresentation.shortName(medal.exercise)), after: Self.showcaseHeight)
    }
}

/// The sets that would earn the medal, and when that may be.
struct NextMedalTargetsSection: View {
    let medal: NextMedal
    let isBackingOff: Bool
    let isDemo: Bool
    /// Off where the page is already about the lift.
    var namesLift = true

    var body: some View {
        let shown = NextMedalPresentation(medal)
        PageSection(
            title: namesLift ? nil : "Next medal",
            help: "One more rep at your record weight, or a small step up in weight, whichever you prefer. Either beats your best estimated one-rep max.",
            spacing: 10
        ) {
            if namesLift {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(medal.exercise)
                        .text(.title)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if isDemo { DemoBadge() }
                }
                Note(medal.next.targets.count > 1 ? "Not earned yet. Either of these would do it." : "Not earned yet. This would do it.")
            }
            HStack(spacing: 10) {
                ForEach(medal.next.targets, id: \.reps) { target in
                    StatTile(
                        title: target.weightKg > medal.next.record.estimate.weightKg ? "Heavier" : "One more rep",
                        value: NextMedalPresentation.set(target)
                    )
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Text(shown.timing)
                .text(.heading)
                .padding(.top, 4)
            Note(shown.explanation)
            if let confidence = shown.confidence {
                ConfidenceBadge(confidence: confidence)
            }
            if let best = medal.next.recentBest, !medal.next.isWithinReach {
                Note("Your best of the last 5 weeks is \(Format.weight(best.value)), so build back up before trying.")
            } else if isBackingOff {
                Note("Today's call is to back off, so save the attempt for another day.")
            }
        }
    }
}

/// Every session's estimate, with the mark to beat across it.
private struct RoadToMedalSection: View {
    let medal: NextMedal

    @State private var selectedDate: Date?

    var body: some View {
        let start = medal.trend.last.map { $0.date.addingTimeInterval(-182 * 86_400) } ?? .distantPast
        let points = medal.trend.filter { $0.date >= start }
            .map { SeriesPoint(date: $0.date, value: Format.weightValue($0.estimate.value)) }
        if let last = points.last, points.count > 1 {
            let picked = selectedDate.flatMap { SeriesPoint.nearest(to: $0, in: points) } ?? last
            PageSection(title: "The road so far", spacing: 8) {
                ChartHeading(value: Format.displayWeight(picked.value), caption: Text(Format.day(picked.date)))
                    .padding(.top, 6)
                LineChartView(
                    points: points,
                    reference: ReferenceLine(
                        value: Format.weightValue(medal.next.record.estimate.value),
                        label: String(localized: "To beat \(Format.weight(medal.next.record.estimate.value))")
                    ),
                    yLabel: { Format.displayWeight($0) }, selection: $selectedDate
                )
                .frame(height: 190)
                Note("Best estimated 1RM of each session, last 6 months.")
                    .padding(.top, 4)
            }
        }
    }
}
