import SwiftUI

/// What stands out today. The rows about a lift open its analysis.
struct InsightsSection: View {
    let insights: [Insight]

    var body: some View {
        PageSection(title: "Insights", spacing: 4) {
            if insights.isEmpty {
                Note("Nothing stands out against your usual today.")
                    .padding(.top, 10)
            }
            DividedRows(data: insights) { insight in
                if let liftID = insight.liftID {
                    NavigationLink(value: liftID) { InsightRow(insight: insight) }
                        .buttonStyle(.plain)
                } else {
                    InsightRow(insight: insight)
                }
            }
        }
    }
}

private struct InsightRow: View {
    let insight: Insight

    var body: some View {
        DisclosureRow(title: insight.title, detail: insight.detail, opens: insight.liftID != nil) {
            Image(systemName: insight.status.symbol)
                .text(.title)
                .foregroundStyle(insight.status.tint)
                .accessibilityHidden(true)
        }
    }
}
