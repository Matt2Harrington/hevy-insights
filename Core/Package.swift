// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Core",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "HevyKit", targets: ["HevyKit"]),
        .library(name: "Engine", targets: ["Engine"]),
        .library(name: "DemoData", targets: ["DemoData"]),
        .library(name: "InsightsData", targets: ["InsightsData"]),
    ],
    targets: [
        // OAuth, API client, paging, response types. No UI, no storage.
        .target(name: "HevyKit"),
        // Pure rules. Foundation only: no network, no database, no HealthKit.
        .target(name: "Engine"),
        // Fixtures that drive the real Engine, for demo mode and tests.
        .target(name: "DemoData", dependencies: ["Engine"]),
        // Turns a Hevy account into Engine inputs: sync, cache, history mapping, routine changes.
        .target(name: "InsightsData", dependencies: ["HevyKit", "Engine", "DemoData"]),
        .testTarget(name: "HevyKitTests", dependencies: ["HevyKit"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine", "DemoData"]),
        .testTarget(name: "InsightsDataTests", dependencies: ["InsightsData", "HevyKit", "Engine", "DemoData"]),
    ]
)
