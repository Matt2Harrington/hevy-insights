import Engine
import InsightsData
import Medals3D
import SwiftUI

/// Round numbers reached, newest first, and how far along the next ones are.
struct MilestonesSection: View {
    let medals: [MilestoneMedal]
    let progress: [MilestoneProgress]

    /// About as many as show at once. These do not wait to be reported as seen.
    private static let firstShown = 6

    var body: some View {
        let first = Set(medals.prefix(Self.firstShown).map(\.id))
        PageSection(
            title: "Milestones",
            help: "For workouts done, weeks in a row, weight lifted in total, and whole pairs of plates on a barbell lift. Unlike a record, a milestone can never be beaten."
        ) {
            if !medals.isEmpty {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(medals) { medal in
                            NavigationLink(value: medal.id) {
                                MilestoneCell(medal: medal, waitsUntilSeen: !first.contains(medal.id))
                            }
                                .buttonStyle(.plain)
                        }
                    }
                    // Room for the shadows, which the row would cut off.
                    .padding(.vertical, 8)
                }
                .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Theme.margin)
                .padding(.vertical, -8)
            }
            if !progress.isEmpty {
                VStack(spacing: 14) {
                    ForEach(progress) { MilestoneProgressRow(progress: $0) }
                }
                .padding(.top, 2)
            }
        }
    }
}

private struct MilestoneCell: View {
    let medal: MilestoneMedal
    let waitsUntilSeen: Bool

    var body: some View {
        let shown = MilestonePresentation(medal)
        VStack(spacing: 6) {
            MedalPicture(design: shown.design, side: 96, waitsUntilSeen: waitsUntilSeen)
                .shadow(color: .black.opacity(0.22), radius: 5, y: 4)
            Text(shown.title)
                .text(.caption)
                .fontWeight(.semibold)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(width: 104)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// "Workouts  82 of 100" over a bar.
private struct MilestoneProgressRow: View {
    let progress: MilestoneProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(progress.kind.name)
                    .text(.body)
                Spacer(minLength: 8)
                Text("\(progress.kind.formatted(progress.current)) of \(progress.kind.formatted(progress.next))")
                    .text(.detail)
                    .foregroundStyle(Theme.label)
            }
            Capsule()
                .fill(Theme.fill)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: progress.fraction > 0 ? max(proxy.size.width * progress.fraction, 6) : 0)
                    }
                }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One milestone, live, with the workout that reached it and how it is counted.
struct MilestoneDetailView: View {
    let medal: MilestoneMedal
    let isDemo: Bool

    private static let showcaseHeight: CGFloat = 420

    var body: some View {
        let shown = MilestonePresentation(medal)
        Page(glow: MilestonePresentation.glow) {
            MedalShowcase(medal: EarnedMedal(medal), height: Self.showcaseHeight)
            PageSection(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(shown.title)
                        .text(.title)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if isDemo { DemoBadge() }
                }
                Note("Yours for good. A milestone cannot be beaten.")
                ValueRow(title: "Reached", value: medal.workoutTitle, note: Format.day(medal.milestone.date))
                Note(medal.milestone.kind.rule)
            }
        }
        .title(Text(shown.title), after: Self.showcaseHeight)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { MedalShareButton(medal: EarnedMedal(medal), isDemo: isDemo) }
        }
    }
}
