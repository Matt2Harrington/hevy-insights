import SwiftUI

/// What stands out today in recovery, load and food.
struct InsightsSection: View {
    let insights: [Insight]

    var body: some View {
        PageSection(title: "Insights", spacing: 4) {
            if insights.isEmpty {
                Note("Nothing stands out against your usual today.")
                    .padding(.top, 10)
            }
            DividedRows(data: insights) { insight in
                InsightRow(insight: insight)
            }
        }
    }
}

private struct InsightRow: View {
    let insight: Insight

    var body: some View {
        DisclosureRow(title: insight.title, detail: insight.detail, opens: false) {
            Image(systemName: insight.status.symbol)
                .text(.title)
                .foregroundStyle(insight.status.tint)
                .accessibilityHidden(true)
        }
    }
}
