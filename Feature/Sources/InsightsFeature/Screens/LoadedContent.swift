import SwiftUI

/// Shows a screen's sections once there is something to show, and a plain state until then.
struct LoadedContent<Sections: View>: View {
    let model: InsightsModel
    let emptyTitle: LocalizedStringResource
    var glow = Theme.glow
    @ViewBuilder let sections: (InsightsContent) -> Sections

    var body: some View {
        if let content = model.content {
            Page(glow: glow) {
                if let problem = model.syncError, !content.isDemo {
                    PageSection {
                        StatusLabel(status: .caution, text: problem)
                            .text(.detail)
                    }
                }
                sections(content)
            }
            .refreshable { await model.reload() }
            .toolbar { DemoToolbarItem(isDemo: content.isDemo) }
        } else if model.activity != .idle {
            SyncProgress(activity: model.activity)
        } else {
            ContentUnavailableView {
                Label {
                    Text(emptyTitle)
                } icon: {
                    Image(systemName: "dumbbell")
                }
            } description: {
                Text(model.syncError ?? "Log a few workouts in Hevy, then sync from the Sources tab.")
            }
            .pageStyle()
        }
    }
}

struct SyncProgress: View {
    let activity: InsightsModel.Activity

    var body: some View {
        VStack(spacing: 12) {
            if case .syncing(let progress) = activity, progress > 0 {
                ProgressView(value: progress)
                    .frame(maxWidth: 220)
            } else {
                ProgressView()
            }
            Note("Syncing your Hevy history")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageStyle()
    }
}

struct DemoToolbarItem: ToolbarContent {
    let isDemo: Bool

    var body: some ToolbarContent {
        if isDemo {
            PlainToolbarItem(placement: .topBarTrailing) { DemoBadge() }
        }
    }
}

/// A toolbar item drawn as it is, without the glass the system puts behind bar items from iOS 26.
struct PlainToolbarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    @ViewBuilder let content: Content

    var body: some ToolbarContent {
        if #available(iOS 26, *) {
            ToolbarItem(placement: placement) { content }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { content }
        }
    }
}
