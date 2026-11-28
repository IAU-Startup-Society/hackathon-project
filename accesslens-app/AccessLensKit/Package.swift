// swift-tools-version: 6.0
// AccessLensKit — local package for the AccessLens iOS app (docs/accesslens/05-system-architecture.md §3.1).
// Dependency rule: feature modules never import each other; navigation between features goes through the app target.
import PackageDescription

let package = Package(
    name: "AccessLensKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "APIClient", targets: ["APIClient"]),
        .library(name: "SpatialKit", targets: ["SpatialKit"]),
        .library(name: "ExploreFeature", targets: ["ExploreFeature"]),
        .library(name: "PlaceFeature", targets: ["PlaceFeature"]),
        .library(name: "ProfileFeature", targets: ["ProfileFeature"]),
        .library(name: "TourFeature", targets: ["TourFeature"]),
        .library(name: "LensFeature", targets: ["LensFeature"]),
        .library(name: "CaptureFeature", targets: ["CaptureFeature"]),
        .library(name: "RouteFeature", targets: ["RouteFeature"]),
    ],
    dependencies: [
        // Contract v0 client generation (versions verified with Xcode 26.4 / Swift 6.3 on 2026-11-27).
        .package(url: "https://github.com/apple/swift-openapi-generator", exact: "1.14.4"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", exact: "1.13.4"),
        .package(url: "https://github.com/apple/swift-openapi-urlsession", exact: "1.4.0"),
    ],
    targets: [
        // Foundation layer
        .target(name: "Domain"),
        // DesignSystem depends on Domain only for the status enum rendered by StatusBadge.
        .target(name: "DesignSystem", dependencies: ["Domain"], resources: [.process("Resources")]),
        // Infrastructure
        // openapi.json is a committed copy of accesslens-backend/packages/contracts/openapi.json
        // (refresh with accesslens-app/scripts/sync-openapi.sh; APIClientTests fail when it is stale).
        .target(
            name: "APIClient",
            dependencies: [
                "Domain",
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
            ],
            plugins: [.plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator")]
        ),
        .target(name: "SpatialKit", dependencies: ["Domain"]),
        // Features (never depend on each other)
        .target(
            name: "ExploreFeature",
            dependencies: ["DesignSystem", "Domain", "APIClient"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "PlaceFeature",
            dependencies: ["DesignSystem", "Domain", "APIClient"],
            resources: [.process("Resources")]
        ),
        .target(name: "ProfileFeature", dependencies: ["DesignSystem", "Domain"], resources: [.process("Resources")]),
        .target(
            name: "TourFeature",
            dependencies: ["DesignSystem", "Domain", "APIClient"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "LensFeature",
            dependencies: ["DesignSystem", "Domain", "APIClient", "SpatialKit"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "CaptureFeature",
            dependencies: ["DesignSystem", "Domain", "APIClient"],
            resources: [.process("Resources")]
        ),
        // AccessPath: indoor routes, manual navigation and barrier reports (docs/indoor-platform/04).
        .target(
            name: "RouteFeature",
            dependencies: ["DesignSystem", "Domain", "APIClient"],
            resources: [.process("Resources")]
        ),
        // Tests
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem", "Domain"]),
        .testTarget(
            name: "APIClientTests",
            dependencies: ["APIClient", "Domain", .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime")],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "ExploreFeatureTests", dependencies: ["ExploreFeature", "Domain"]),
        .testTarget(name: "TourFeatureTests", dependencies: ["TourFeature", "Domain"]),
        .testTarget(name: "ProfileFeatureTests", dependencies: ["ProfileFeature", "Domain"]),
        .testTarget(name: "PlaceFeatureTests", dependencies: ["PlaceFeature", "Domain"]),
        .testTarget(name: "SpatialKitTests", dependencies: ["SpatialKit"]),
        .testTarget(name: "LensFeatureTests", dependencies: ["LensFeature", "Domain", "SpatialKit"]),
        .testTarget(name: "CaptureFeatureTests", dependencies: ["CaptureFeature", "Domain"]),
        .testTarget(name: "RouteFeatureTests", dependencies: ["RouteFeature", "Domain"]),
    ]
)
