import Engine
import SwiftUI

/// What tends to come before a better session, a longer night or a higher HRV. Each row opens the
/// days behind it.
struct CorrelationsSection: View {
    let findings: [CorrelationFinding]

    @State private var outcome = CorrelationFinding.Outcome.strength

    var body: some View {
        let outcomes = CorrelationFinding.Outcome.allCases.filter { outcome in findings.contains { $0.outcome == outcome } }
        PageSection(
            title: "Correlations",
            help: "The last \(CorrelationAnalysis.Settings().windowDays) days, compared day by day. A bar to the right means the two rise together, to the left that one falls as the other rises, and a longer bar is a closer match. Only blue bars are clearer than chance. Moving together does not show that one causes the other."
        ) {
            if let shown = outcomes.contains(outcome) ? outcome : outcomes.first {
                ChipPicker(
                    options: outcomes.map { Option(value: $0, title: $0.name) },
                    selection: Binding { shown } set: { outcome = $0 }
                )
                Note(shown.description)
                DividedRows(data: findings.filter { $0.outcome == shown }) { finding in
                    NavigationLink(value: finding.id) { CorrelationRow(finding: finding) }
                        .buttonStyle(.plain)
                }
                .padding(.vertical, -8)
            } else {
                Note("Nothing to compare yet. This needs sleep, recovery or logged food from Apple Health on the same days as your training.")
            }
        }
    }
}

private struct CorrelationRow: View {
    let finding: CorrelationFinding

    var body: some View {
        let shown = CorrelationPresentation(finding)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(finding.factor.name)
                        .text(.body)
                    Text(finding.factor.timing)
                        .text(.caption)
                        .foregroundStyle(Theme.label)
                    Spacer(minLength: 8)
                    if let coefficient = shown.coefficient {
                        Text(coefficient)
                            .text(.detail)
                            .monospacedDigit()
                            .foregroundStyle(finding.confidence == nil ? Theme.label : Theme.ink)
                    }
                }
                if let coefficient = finding.coefficient {
                    CorrelationBar(coefficient: coefficient, isPattern: finding.confidence != nil)
                }
                // The confidence goes under the summary when both do not fit on one line.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        summary(shown.summary)
                        Spacer(minLength: 0)
                        confidence
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        summary(shown.summary)
                        confidence
                    }
                }
            }
            RowChevron()
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func summary(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .text(.detail)
            .foregroundStyle(finding.confidence == nil ? Theme.label : Theme.ink)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var confidence: some View {
        if let confidence = finding.confidence {
            ConfidenceBadge(confidence: confidence)
        }
    }
}

/// A coefficient as a bar from the middle: right when two things rise together, left when they
/// move in opposite directions.
struct CorrelationBar: View {
    let coefficient: Double
    let isPattern: Bool

    var body: some View {
        GeometryReader { proxy in
            let half = proxy.size.width / 2
            let length = max(half * min(abs(coefficient), 1), 2)
            RoundedRectangle(cornerRadius: 2)
                .fill(isPattern ? Theme.accent : Theme.barMuted)
                .frame(width: length)
                .offset(x: coefficient < 0 ? half - length : half)
        }
        .frame(height: 10)
        .background(Theme.fill, in: .rect(cornerRadius: 2))
        .overlay { Theme.label.frame(width: 1, height: 16) }
        .padding(.vertical, 3)
        .accessibilityHidden(true)
    }
}
