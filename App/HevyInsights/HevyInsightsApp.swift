import HealthImport
import HevyConnect
import InsightsFeature
import SwiftUI

/// The container app. Everything the person sees is the Insights feature; this file only
/// supplies what a host app must: a Hevy account and a source of recovery data.
///
/// Inside the Hevy app the same feature would be given the app's own session and health
/// access in place of the two adapters used here.
@main
struct HevyInsightsApp: App {
    @State private var host = Host()
    @State private var isReady = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isReady {
                    InsightsView(model: host.model)
                        .hevySignInPresenter(for: host.hevy)
                }
            }
            // A kept sign-in is restored before the first screen, so a returning person
            // never sees demo data flash by.
            .task {
                await host.hevy.restore()
                await host.health.restore()
                isReady = true
            }
        }
    }
}

@MainActor
private final class Host {
    /// Nil configuration (no Hevy app in this build) leaves a personal API key as the only way to connect.
    let hevy = ConnectedHevyAccount(configuration: .fromInfoPlist())
    let health = AppleHealthSource()
    let model: InsightsModel

    init() {
        model = InsightsModel(hevy: hevy, recovery: health, nutrition: health)
    }
}
