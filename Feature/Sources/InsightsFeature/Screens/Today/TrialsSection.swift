import Engine
import InsightsData
import SwiftUI

/// Routine changes that were saved from here, and whether their lift has moved since.
struct TrialsSection: View {
    let trials: [TrialReport]
    /// Nil where they cannot be removed, as in the demo.
    let stopFollowing: ((TrialReport.ID) -> Void)?

    var body: some View {
        PageSection(
            title: "Did it work?",
            help: "Each routine change you save is followed for 8 weeks from the first workout you do with it. This compares before and after. Other things change in the same weeks, so it does not prove the routine is why.",
            spacing: 4
        ) {
            DividedRows(data: trials) { report in
                TrialRow(report: report, stopFollowing: stopFollowing)
            }
        }
    }
}

private struct TrialRow: View {
    let report: TrialReport
    let stopFollowing: ((TrialReport.ID) -> Void)?

    var body: some View {
        let shown = TrialPresentation(report)
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: shown.status.symbol)
                .text(.title)
                .foregroundStyle(shown.status.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(report.trial.routineTitle)
                    .text(.caption)
                    .foregroundStyle(Theme.label)
                Text(shown.headline)
                    .text(.body)
                Note(shown.detail)
                if let confidence = report.review.confidence {
                    ConfidenceBadge(confidence: confidence)
                        .padding(.top, 4)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if let stopFollowing {
                Menu {
                    Button("Stop following", role: .destructive) { stopFollowing(report.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Theme.label)
                        .frame(width: 32, height: 32)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Options for \(report.trial.routineTitle)")
            }
        }
        .padding(.vertical, 14)
    }
}
