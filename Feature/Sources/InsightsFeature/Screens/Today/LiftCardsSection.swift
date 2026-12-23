import Engine
import InsightsData
import SwiftUI

/// Every main lift with something to say about it, a card each: how it is moving, what most
/// likely explains a stall, and what to try. A card opens the lift's analysis.
struct LiftCardsSection: View {
    let lifts: [LiftReport]
    let isBackingOff: Bool

    var body: some View {
        PageSection(
            title: "Your lifts",
            help: "The lifts you train most, stalled ones first. In each chart the shaded part is the 5 weeks being judged, and the dashed line is the best of the 12 weeks before."
        ) {
            if let summary { Note(summary) }
            CardRow(data: lifts) { lift in
                NavigationLink(value: lift.id) { LiftCard(lift: lift, isBackingOff: isBackingOff) }
                    .buttonStyle(.plain)
            }
        }
    }

    /// The lifts worth a card: those with enough sessions to judge.
    static func shown(_ lifts: [LiftReport]) -> [LiftReport] {
        lifts.filter { $0.assessment.evidence != nil }
    }

    /// What the cards have in common, which none of them can say alone.
    private var summary: LocalizedStringResource? {
        let stalled = lifts.count { $0.assessment.status == .stalled }
        guard lifts.count > 1 else { return nil }
        if stalled == 0 { return "All \(lifts.count) improving." }
        if stalled >= 3, stalled * 2 >= lifts.count {
            return "\(stalled) of \(lifts.count) have not improved in 5 weeks. When that many stall together, look first at what they share, such as sleep, food or total work."
        }
        return "\(lifts.count - stalled) of \(lifts.count) improving over the last 5 weeks."
    }
}

private struct LiftCard: View {
    let lift: LiftReport
    let isBackingOff: Bool

    var body: some View {
        let shown = LiftPresentation(lift.assessment, windowDays: lift.windowDays, baselineDays: lift.baselineDays)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lift.name)
                        .text(.heading)
                    StatusLabel(status: shown.status, text: shown.headline)
                        .text(.detail)
                }
                Spacer(minLength: 0)
                RowChevron()
                    .padding(.top, 4)
            }
            if let numbers = lift.assessment.evidence {
                TrendStrip(
                    points: lift.trend, start: numbers.windowStart.addingTimeInterval(-Double(lift.baselineDays) * 86_400),
                    window: numbers.windowStart...lift.assessedAt, best: numbers.baselineBest.value
                )
                .frame(height: 76)
                Text("Best estimated 1RM")
                    .text(.caption)
                    .foregroundStyle(Theme.label)
                    .padding(.bottom, -6)
                HStack(alignment: .top) {
                    StatColumn(title: "Last \(lift.windowDays / 7) weeks", value: Format.weight(numbers.windowBest.value))
                    Spacer(minLength: 8)
                    StatColumn(title: "Best before", value: Format.weight(numbers.baselineBest.value))
                    Spacer(minLength: 8)
                    StatColumn(title: "Change", value: Format.percentChange(numbers.change))
                }
            }
            Theme.hairline.frame(height: 1)
            if lift.assessment.status == .stalled {
                StallExplanation(findings: lift.likelyFindings.map { FindingPresentation($0.finding) })
            } else if let medal = lift.nextMedal {
                PaceOutlook(medal: medal)
            }
            if let medal = lift.nextMedal {
                NextMedalLine(medal: medal, isBackingOff: isBackingOff)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the analysis")
    }
}

/// Where an improving lift is heading.
private struct PaceOutlook: View {
    let medal: NextMedal

    var body: some View {
        let shown = NextMedalPresentation(medal)
        VStack(alignment: .leading, spacing: 6) {
            Text("Next record")
                .text(.caption)
                .foregroundStyle(Theme.label)
            Text(shown.timing)
                .text(.bodyStrong)
            Note(shown.explanation)
            if let confidence = shown.confidence {
                ConfidenceBadge(confidence: confidence)
            }
        }
    }
}

/// The likeliest explanation with its numbers, what to try, and the others that fit.
private struct StallExplanation: View {
    let findings: [FindingPresentation]

    var body: some View {
        if let first = findings.first {
            VStack(alignment: .leading, spacing: 6) {
                Text("Most likely explanation")
                    .text(.caption)
                    .foregroundStyle(Theme.label)
                Text(first.title)
                    .text(.bodyStrong)
                Note(first.evidence)
                if let confidence = first.confidence {
                    ConfidenceBadge(confidence: confidence)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lightbulb")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text(first.suggestion)
            }
            .text(.detail)
            if findings.count > 1 {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Also fits")
                        .text(.caption)
                        .foregroundStyle(Theme.label)
                    ForEach(findings.dropFirst()) { finding in
                        Text(finding.title)
                            .text(.detail)
                    }
                }
            }
        } else {
            Note("Nothing checked so far explains it.")
        }
    }
}

private struct NextMedalLine: View {
    let medal: NextMedal
    let isBackingOff: Bool

    var body: some View {
        let shown = NextMedalPresentation(medal)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "medal.fill")
                .foregroundStyle(Theme.medal)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(String(localized: shown.targets)) for a medal")
                    .text(.detail)
                if isBackingOff {
                    Text("For another day: today's call is to back off")
                        .text(.caption)
                        .foregroundStyle(Theme.label)
                }
            }
        }
    }
}
