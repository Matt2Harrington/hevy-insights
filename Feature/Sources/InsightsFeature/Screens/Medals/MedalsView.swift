import Engine
import InsightsData
import Medals3D
import SwiftUI

/// Every personal record as a medal: the latest one live, the ones still to earn, milestones, what
/// the metals mean, and the shelves.
public struct InsightsMedalsView: View {
    let model: InsightsModel

    public init(model: InsightsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            LoadedContent(model: model, emptyTitle: "No medals yet", glow: RecordMark.Standing.current.glow) { content in
                if let latest = content.medals.first {
                    BalancedColumns {
                        LatestMedalSection(medal: latest)
                        if !content.nextMedals.isEmpty {
                            NextMedalsSection(medals: content.nextMedals, isBackingOff: content.isBackingOff)
                        }
                        MilestonesSection(medals: content.milestones, progress: content.milestoneProgress)
                        MedalSummarySection(medals: content.medals, now: content.today.date)
                    }
                    MedalShelves(medals: content.medals)
                } else {
                    PageSection {
                        Note("Medals show here once you beat something you have done before. The first time you do an exercise sets the mark to beat.")
                    }
                    if !content.milestoneProgress.isEmpty {
                        MilestonesSection(medals: content.milestones, progress: content.milestoneProgress)
                    }
                }
            }
            .onAppear { model.celebrateDemoMedals() }
            .title(Text("Medals"), after: model.content?.medals.isEmpty == false ? MedalShowcase.usualHeight : nil)
            .navigationDestination(for: Medal.ID.self) { id in
                if let content = model.content, let medal = content.medals.first(where: { $0.id == id }) {
                    MedalDetailView(medal: medal, line: content.medals.line(of: medal), isDemo: content.isDemo)
                }
            }
            .navigationDestination(for: Milestone.ID.self) { id in
                if let content = model.content, let medal = content.milestones.first(where: { $0.id == id }) {
                    MilestoneDetailView(medal: medal, isDemo: content.isDemo)
                }
            }
            .navigationDestination(for: NextMedal.ID.self) { id in
                if let content = model.content, let medal = content.nextMedals.first(where: { $0.id == id }) {
                    NextMedalDetailView(medal: medal, isBackingOff: content.isBackingOff, isDemo: content.isDemo)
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

/// The dark inside of the case, behind the medal on a shared card in light and dark mode alike.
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

/// A live medal in a pool of light, hanging from the top of the window. Belongs at the top of a
/// page: its ribbon carries on behind the bars and fades out before the clock.
struct MedalShowcase: View {
    static let usualHeight: CGFloat = 380

    let design: MedalDesign
    let glow: Color
    let label: Text
    let backLabel: Text
    var height = Self.usualHeight
    /// Comes down from above on its ribbon and swings to a stop, instead of hanging there already.
    var dropsIn = false
    var onLanding: @MainActor () -> Void = {}

    @State private var isHanging = false
    @State private var swings = 0
    @Environment(\.pageTopInset) private var headroom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        MedalStage(
            design: design, headroom: headroom, label: label, backLabel: backLabel, turnOverLabel: Text("Turn over"),
            onReady: drop
        )
        // A different medal is a different stage, not the same one with new lettering.
        .id(design)
        .keyframeAnimator(initialValue: 0.0, trigger: swings) { stage, angle in
            stage.rotationEffect(.degrees(angle), anchor: .top)
        } keyframes: { _ in
            SpringKeyframe(-5, duration: 0.28)
            SpringKeyframe(3.4, duration: 0.42)
            SpringKeyframe(-1.8, duration: 0.42)
            SpringKeyframe(0, duration: 0.6)
        }
        .offset(y: dropsIn && !isHanging && !reduceMotion ? -(height + headroom) : 0)
        .frame(maxWidth: .infinity)
        .frame(height: height + headroom)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(gradient: .fading(.black), startPoint: .bottom, endPoint: UnitPoint(x: 0.5, y: 0.2))
                    .frame(height: headroom)
                Color.black
            }
        }
        .padding(.top, -headroom)
        .background {
            // Far wider than the medal, and faded to nothing long before its own edge.
            RadialGradient(
                gradient: .fading(glow), center: .center, startRadius: 0, endRadius: height * 0.8
            )
            .frame(width: height * 1.6, height: height * 1.6)
            .offset(y: height * 0.12)
            .accessibilityHidden(true)
        }
    }

    private func drop() {
        guard dropsIn, !isHanging else { return }
        guard !reduceMotion else {
            isHanging = true
            onLanding()
            return
        }
        withAnimation(.spring(duration: 0.6, bounce: 0.32)) { isHanging = true }
        Task {
            // The first time it reaches the end of its ribbon, before it bounces.
            try? await Task.sleep(for: .milliseconds(330))
            swings += 1
            onLanding()
        }
    }
}

extension MedalShowcase {
    init(
        medal: EarnedMedal, height: CGFloat = usualHeight, dropsIn: Bool = false,
        onLanding: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            design: medal.design, glow: medal.glow, label: medal.spoken, backLabel: medal.spokenBack,
            height: height, dropsIn: dropsIn, onLanding: onLanding
        )
    }
}

private struct LatestMedalSection: View {
    let medal: Medal

    var body: some View {
        let shown = MedalPresentation(medal)
        VStack(spacing: 0) {
            MedalShowcase(medal: EarnedMedal(medal))
            NavigationLink(value: medal.id) {
                VStack(spacing: 4) {
                    Text("Latest medal")
                        .text(.caption)
                        .foregroundStyle(Theme.label)
                    HStack(spacing: 6) {
                        Text(medal.exercise)
                            .text(.title)
                        RowChevron()
                    }
                    Text("\(String(localized: medal.mark.kind.name)), \(shown.value)")
                        .text(.body)
                    Text(Format.day(medal.mark.date))
                        .text(.detail)
                        .foregroundStyle(Theme.label)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}
