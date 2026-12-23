// swift-tools-version: 6.2
import PackageDescription

// The Insights feature as it would be added to an app: one UI module plus two optional
// adapters. An app that already has a Hevy session and its own health access links
// `InsightsFeature` alone and supplies both through the protocols in Hosting.swift.
let package = Package(
    name: "InsightsFeature",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "InsightsFeature", targets: ["InsightsFeature"]),
        .library(name: "HevyConnect", targets: ["HevyConnect"]),
        .library(name: "HealthImport", targets: ["HealthImport"]),
    ],
    dependencies: [.package(path: "../Core")],
    targets: [
        // Screens, charts and the view model. Knows nothing about how sign-in or HealthKit work.
        .target(
            name: "InsightsFeature",
            dependencies: [
                "Medals3D",
                .product(name: "Engine", package: "Core"),
                .product(name: "HevyKit", package: "Core"),
                .product(name: "InsightsData", package: "Core"),
                .product(name: "DemoData", package: "Core"),
            ]
        ),
        // Medals drawn with RealityKit: one live, or still pictures of many. Every shape, material
        // and light is generated, and it depends on nothing else here.
        .target(name: "Medals3D"),
        // "Connect with Hevy" for an app outside Hevy: OAuth through the token broker, tokens in the Keychain.
        .target(
            name: "HevyConnect",
            dependencies: ["InsightsFeature", .product(name: "HevyKit", package: "Core")]
        ),
        // Sleep, heart rate variability and resting heart rate from Apple Health, read on device.
        .target(
            name: "HealthImport",
            dependencies: ["InsightsFeature", .product(name: "Engine", package: "Core")]
        ),
    ]
)
