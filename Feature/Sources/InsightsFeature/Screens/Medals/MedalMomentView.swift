import Engine
import InsightsData
import Medals3D
import SwiftUI

/// Medals earned since the app was last looked at.
@MainActor
struct MedalMoment: Identifiable {
    /// The one worth showing, from the latest workout.
    let featured: EarnedMedal
    let others: [EarnedMedal]
    let isDemo: Bool

    let id: EarnedMedal.ID

    /// Nil when there are none.
    init?(_ medals: [EarnedMedal], isDemo: Bool) {
        guard let latest = medals.map(\.date).max() else { return nil }
        let candidates = medals.filter { $0.date == latest }
        guard let featured = candidates.min(by: { $0.rank < $1.rank }) else { return nil }
        self.featured = featured
        id = featured.id
        others = medals.filter { $0.id != featured.id }.sorted { $0.date != $1.date ? $0.date > $1.date : $0.rank < $1.rank }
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
        NavigationStack {
            Page(glow: medal.glow) {
                MedalShowcase(medal: medal, height: medalHeight, dropsIn: true) { hasLanded = true }
                VStack(spacing: 6) {
                    Text(medal.kicker)
                        .text(.detail)
                        .foregroundStyle(Theme.label)
                    Text(medal.name)
                        .text(.hero)
                        .accessibilityAddTraits(.isHeader)
                    Text(medal.detail)
                        .text(.heading)
                    if let note = medal.note { Note("\(note)") }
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
    let medals: [EarnedMedal]

    /// More than this would be a second medal case.
    private static let limit = 8

    var body: some View {
        PageSection(title: "Also earned") {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(medals.prefix(Self.limit)) { medal in
                        VStack(spacing: 4) {
                            MedalPicture(design: medal.design, side: 84, waitsUntilSeen: false)
                            Text(medal.value)
                                .text(.caption)
                                .foregroundStyle(Theme.accent)
                            Text(medal.kind)
                                .text(.micro)
                                .foregroundStyle(Theme.label)
                        }
                        .multilineTextAlignment(.center)
                        .frame(width: 92)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(medal.spoken)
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
