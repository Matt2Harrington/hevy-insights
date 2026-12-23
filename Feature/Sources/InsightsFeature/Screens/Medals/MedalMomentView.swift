import Engine
import InsightsData
import Medals3D
import SwiftUI

/// Medals earned since the app was last looked at.
struct MedalMoment: Identifiable, Equatable {
    /// The one worth showing: from the latest workout, the kind that says the most.
    let featured: Medal
    let others: [Medal]
    let isDemo: Bool

    var id: Medal.ID { featured.id }

    /// Nil when there are none.
    init?(_ medals: [Medal], isDemo: Bool) {
        // A one-rep max or a heaviest weight means more to people than a volume.
        let order: [RecordKind] = [.bestOneRepMax, .heaviestWeight, .longestDistance, .longestTime, .mostReps]
        func rank(_ medal: Medal) -> Int { order.firstIndex(of: medal.id.kind) ?? order.count }
        guard let latest = medals.map(\.mark.date).max() else { return nil }
        let candidates = medals.filter { $0.mark.date == latest }
        guard let featured = candidates.min(by: { rank($0) < rank($1) }) else { return nil }
        self.featured = featured
        others = medals.filter { $0.id != featured.id }
        self.isDemo = isDemo
    }
}

/// A new medal, dropping in on its ribbon.
struct MedalMomentView: View {
    let moment: MedalMoment

    @State private var hasLanded = false
    /// About half the window, so the words under the medal fit on a short one.
    @State private var medalHeight: CGFloat = 400
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let medal = moment.featured
        let shown = MedalPresentation(medal)
        NavigationStack {
            Page(glow: medal.mark.standing.glow) {
                MedalShowcase(medal: medal, height: medalHeight, dropsIn: true) { hasLanded = true }
                VStack(spacing: 6) {
                    Text("New record")
                        .text(.detail)
                        .foregroundStyle(Theme.label)
                    Text(medal.exercise)
                        .text(.hero)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(String(localized: medal.mark.kind.name)), \(shown.value)")
                        .text(.heading)
                    Note("\(shown.gain) on \(medal.mark.kind.formatted(medal.mark.previous))")
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.margin)
                .opacity(hasLanded ? 1 : 0)
                .offset(y: hasLanded ? 0 : 12)
                if !moment.others.isEmpty {
                    OtherNewMedals(medals: moment.others)
                        .opacity(hasLanded ? 1 : 0)
                }
            }
            .animation(.smooth(duration: 0.45), value: hasLanded)
            .safeAreaBar(edge: .bottom) {
                Button("Put it in the case") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 420)
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, 8)
            }
            .toolbar {
                if moment.isDemo {
                    PlainToolbarItem(placement: .topBarLeading) { DemoBadge() }
                }
                ToolbarItem(placement: .topBarTrailing) { MedalShareButton(medal: medal, isDemo: moment.isDemo) }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { medalHeight = min(max($0 * 0.5, 240), 400) }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hasLanded)
        .task {
            // Says what was earned even if the medal itself cannot be drawn.
            try? await Task.sleep(for: .seconds(4))
            hasLanded = true
        }
    }
}

private struct OtherNewMedals: View {
    let medals: [Medal]

    /// More than this would be a second medal case.
    private static let limit = 8

    var body: some View {
        PageSection(title: "Also earned") {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(medals.prefix(Self.limit)) { medal in
                        let shown = MedalPresentation(medal)
                        VStack(spacing: 4) {
                            MedalPicture(design: shown.design, side: 84, waitsUntilSeen: false)
                            Text(shown.value)
                                .text(.caption)
                                .foregroundStyle(Theme.accent)
                            Text(medal.mark.kind.name)
                                .text(.micro)
                                .foregroundStyle(Theme.label)
                        }
                        .multilineTextAlignment(.center)
                        .frame(width: 92)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(shown.spoken)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            if medals.count > Self.limit {
                Note("And \(medals.count - Self.limit) more in the case.")
            }
        }
    }
}
