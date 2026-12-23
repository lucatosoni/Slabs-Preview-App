// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "InspectionEngine",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "InspectionEngine", targets: ["InspectionEngine"]),
    ],
    targets: [
        .target(name: "InspectionEngine"),
        .testTarget(name: "InspectionEngineTests", dependencies: ["InspectionEngine"]),
    ]
)
