import Engine
import SwiftUI

/// One pair of measurements: every day that has both, and how the results compare.
struct CorrelationDetailView: View {
    let finding: CorrelationFinding
    let isDemo: Bool

    var body: some View {
        let shown = CorrelationPresentation(finding)
        Page {
            PageSection(spacing: 10) {
                StatusLabel(status: shown.status, text: shown.headline)
                    .text(.title)
                Note(shown.explanation)
                if let confidence = finding.confidence {
                    ConfidenceBadge(confidence: confidence)
                }
            }
            CorrelationChartSection(finding: finding)
            CorrelationNumbersSection(finding: finding)
        }
        .navigationTitle(Text(shown.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { DemoToolbarItem(isDemo: isDemo) }
    }
}

private struct CorrelationChartSection: View {
    let finding: CorrelationFinding

    @State private var picked: ScatterPoint?

    var body: some View {
        let points = finding.points.map { ScatterPoint(id: $0.date, x: $0.factor, y: $0.outcome) }
        PageSection(
            title: "Day by day",
            help: "Each dot is one day. Further right is higher \(String(localized: finding.factor.nameInText)), further up is higher \(String(localized: finding.outcome.nameInText))."
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if let picked {
                    ChartHeading(
                        value: finding.outcome.formatted(picked.y),
                        caption: Text("\(finding.factor.formatted(picked.x)), \(ChartAxis.day(picked.id))")
                    )
                } else {
                    ChartHeading(
                        value: String(localized: finding.outcome.name),
                        caption: Text("by \(String(localized: finding.factor.nameInText)), \(String(localized: finding.factor.timing))")
                    )
                }
                ScatterChartView(
                    points: points, levels: levels, yLabel: { finding.outcome.axisLabel($0) },
                    xLabel: { finding.factor.axisLabel($0) }, picked: $picked
                )
                .frame(height: 240)
                .padding(.top, 6)
                Note(finding.outcome.description)
                    .padding(.top, 4)
                if !levels.isEmpty, let split = finding.split {
                    Note("Dashed lines: the average up to \(finding.factor.formatted(split.middle)), and the average above it.")
                }
            }
        }
    }

    private var levels: [ScatterChartView.Level] {
        let values = finding.points.map(\.factor)
        // Averages are only drawn where they mean something; otherwise they suggest a pattern.
        guard finding.confidence != nil, let split = finding.split, let low = values.min(), let high = values.max()
        else { return [] }
        return [
            .init(id: 0, from: low, to: split.middle, value: split.rest),
            .init(id: 1, from: split.middle, to: high, value: split.above),
        ]
    }
}

private struct CorrelationNumbersSection: View {
    let finding: CorrelationFinding

    var body: some View {
        let shown = CorrelationPresentation(finding)
        PageSection(title: "Average \(String(localized: finding.outcome.nameInText))") {
            if let split = finding.split {
                let groups = shown.groups(split)
                HStack(spacing: 12) {
                    GroupTile(title: groups.rest, value: finding.outcome.formatted(split.rest), days: split.daysRest)
                    GroupTile(title: groups.above, value: finding.outcome.formatted(split.above), days: split.daysAbove)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                if let coefficient = shown.coefficient {
                    ValueRow(
                        title: "Correlation", value: coefficient,
                        help: "From -1 to +1. At 0 the two are unrelated, and near either end one follows the other closely. Days are ranked first (Spearman), so a single extreme day counts for little."
                    )
                    .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
                }
                ValueRow(title: "Days compared", value: finding.points.count.formatted())
            }
            .padding(.vertical, -8)
        }
    }
}

private struct GroupTile: View {
    let title: LocalizedStringResource
    let value: String
    let days: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .text(.detail)
            Text(value)
                .text(.heading)
            Text("^[\(days) day](inflect: true)")
                .text(.caption)
                .foregroundStyle(Theme.label)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay { RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.hairline) }
        .accessibilityElement(children: .combine)
    }
}
