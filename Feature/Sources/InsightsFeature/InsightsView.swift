import SwiftUI

/// The whole feature behind one view, for a host that wants it as it stands.
///
/// A host with its own navigation uses the screens directly instead: `InsightsTodayView`,
/// `InsightsLiftsView`, `InsightsMedalsView` and `InsightsConnectionsView`, all driven by the
/// same `InsightsModel`.
///
/// The same structure is used at every window size, so folding or unfolding an iPhone Duo
/// keeps the selected tab, the scroll position and the open lift.
public struct InsightsView: View {
    let model: InsightsModel

    @Environment(\.scenePhase) private var scenePhase

    public init(model: InsightsModel) {
        self.model = model
    }

    public var body: some View {
        @Bindable var model = model
        TabView {
            Tab("Today", systemImage: "heart.text.square") {
                InsightsTodayView(model: model)
            }
            Tab("Lifts", systemImage: "dumbbell") {
                InsightsLiftsView(model: model)
            }
            Tab("Medals", systemImage: "medal") {
                InsightsMedalsView(model: model)
            }
            Tab("Sources", systemImage: "link") {
                InsightsConnectionsView(model: model)
            }
        }
        .tint(Theme.accent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshIfStale() } }
        }
        .fullScreenCover(item: $model.medalMoment) { MedalMomentView(moment: $0) }
    }
}

#Preview {
    InsightsView(model: InsightsModel(hevy: NoHevyAccount(), recovery: NoRecoverySource()))
}
