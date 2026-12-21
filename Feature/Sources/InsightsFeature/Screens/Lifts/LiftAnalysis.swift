import Engine
import InsightsData
import SwiftUI

/// The stall call and the numbers behind it.
struct LiftStatusSection: View {
    let presentation: LiftPresentation
    let confidence: Confidence?

    var body: some View {
        PageSection(title: "Trend", spacing: 10) {
            StatusLabel(status: presentation.status, text: presentation.headline)
                .text(.title)
            Note(presentation.evidence)
            if let confidence {
                ConfidenceBadge(confidence: confidence)
            }
        }
    }
}

/// The explanations tested against a stalled lift, the likely ones first.
struct LiftFindingsSection: View {
    let isStalled: Bool
    let likely: [FindingReport]
    let other: [Finding]
    let preview: (RoutineChange) -> Void

    var body: some View {
        PageSection(
            title: likely.isEmpty ? "Possible explanations" : "What most likely explains it",
            help: "A pattern here is consistent with the stall. It does not prove a cause. Not checked yet: recovery, fatigue, exercise order and body weight."
        ) {
            if !isStalled {
                Note("Explanations are only looked for once a lift has stalled.")
            } else if likely.isEmpty {
                Note("Nothing checked so far explains it.")
            }
            ForEach(likely) { report in
                LikelyFinding(finding: FindingPresentation(report.finding), change: report.change, preview: preview)
            }
            if !other.isEmpty {
                SectionLabel(title: "Also checked")
                    .padding(.top, 4)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(other) { finding in
                        OtherFinding(finding: FindingPresentation(finding), wasTested: finding.verdict == .doesNotHold)
                    }
                }
            }
            if isStalled {
                Text("A pattern here is consistent with the stall. It does not prove a cause.")
                    .text(.caption)
                    .foregroundStyle(Theme.label)
            }
        }
    }
}

private struct LikelyFinding: View {
    let finding: FindingPresentation
    let change: RoutineChange?
    let preview: (RoutineChange) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(finding.title)
                .text(.heading)
            Note(finding.evidence)
            if let confidence = finding.confidence {
                ConfidenceBadge(confidence: confidence)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lightbulb")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text(finding.suggestion)
            }
            .text(.detail)
            if let change {
                Button("Preview Routine") { preview(change) }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 2)
            } else if finding.id != .nutrition {
                // Food is not changed through a routine, so that finding never has a preview to miss.
                Note("No routine of yours can be copied for this change, so there is nothing to preview.")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.hairline) }
    }
}

private struct OtherFinding: View {
    let finding: FindingPresentation
    let wasTested: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: wasTested ? "xmark.circle" : "questionmark.circle")
                .foregroundStyle(Theme.label)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(finding.title)
                    .text(.body)
                if wasTested {
                    Note("Checked, and the data does not show it.")
                }
                Note(finding.evidence)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
