import Engine
import InsightsData
import Medals3D
import SwiftUI

/// Every personal record as a medal: the latest one live, what the metals mean, and the shelves.
public struct InsightsMedalsView: View {
    let model: InsightsModel

    public init(model: InsightsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            LoadedContent(model: model, emptyTitle: "No medals yet") { content in
                if let latest = content.medals.first {
                    BalancedColumns {
                        LatestMedalSection(medal: latest)
                        MedalSummarySection(medals: content.medals, now: content.today.date)
                    }
                    MedalShelves(medals: content.medals)
                } else {
                    PageSection {
                        Note("Medals show here once you beat something you have done before. The first time you do an exercise sets the mark to beat.")
                    }
                }
            }
            .navigationTitle("Medals")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Medal.ID.self) { id in
                if let content = model.content, let medal = content.medals.first(where: { $0.id == id }) {
                    MedalDetailView(medal: medal, line: content.medals.line(of: medal), isDemo: content.isDemo)
                }
            }
        }
    }
}

extension [Medal] {
    /// The medals for the same record of the same exercise, oldest first.
    func line(of medal: Medal) -> [Medal] {
        filter { $0.id.templateID == medal.id.templateID && $0.id.kind == medal.id.kind }.reversed()
    }
}

/// The dark inside of the case, behind a live medal in light and dark mode alike.
struct CaseLining: View {
    var body: some View {
        GeometryReader { proxy in
            RadialGradient(
                colors: [Color(light: 0x222C3E, dark: 0x222C3E), Color(light: 0x080D17, dark: 0x080D17)],
                center: .center, startRadius: 0, endRadius: max(proxy.size.width, proxy.size.height) * 0.62
            )
        }
        .accessibilityHidden(true)
    }
}

/// A live medal on the lining, across the full width of its section.
struct MedalShowcase: View {
    let medal: Medal
    var height: CGFloat = 380

    var body: some View {
        let shown = MedalPresentation(medal)
        MedalStage(design: shown.design, label: shown.spoken, backLabel: shown.spokenBack, turnOverLabel: Text("Turn over"))
            // A different medal is a different stage, not the same one with new lettering.
            .id(shown.design)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { CaseLining().ignoresSafeArea(edges: .horizontal) }
    }
}

private struct LatestMedalSection: View {
    let medal: Medal

    var body: some View {
        let shown = MedalPresentation(medal)
        VStack(spacing: 0) {
            MedalShowcase(medal: medal)
            NavigationLink(value: medal.id) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Latest medal")
                            .text(.caption)
                            .foregroundStyle(Theme.label)
                        Text(medal.exercise)
                            .text(.heading)
                            .foregroundStyle(Theme.accent)
                        Text("\(String(localized: medal.mark.kind.name)), \(Format.day(medal.mark.date))")
                            .text(.detail)
                            .foregroundStyle(Theme.label)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(shown.value)
                        .text(.heading)
                    RowChevron()
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
        .background(Theme.page, ignoresSafeAreaEdges: .horizontal)
    }
}
