// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Stationhouse",
    platforms: [
        .iOS(.v27),
        .macOS(.v27)
    ],
    products: [
        .library(name: "StationhouseKit", targets: ["StationhouseKit"])
    ],
    targets: [
        .target(
            name: "StationhouseKit",
            path: "Sources/StationhouseKit",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "StationhouseKitTests",
            dependencies: ["StationhouseKit"],
            path: "Tests/StationhouseKitTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
