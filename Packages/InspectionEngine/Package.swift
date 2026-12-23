// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "InspectionEngine",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "InspectionEngine", targets: ["InspectionEngine"]),
    ],
    targets: [
        .target(
            name: "InspectionEngine",
            swiftSettings: [
                // Per-pixel loops are ~50× slower unoptimised: optimise the engine in Debug too.
                .unsafeFlags(["-O"], .when(configuration: .debug)),
            ]
        ),
        .testTarget(name: "InspectionEngineTests", dependencies: ["InspectionEngine"]),
    ]
)
