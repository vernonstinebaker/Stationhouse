// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Stationhouse",
    platforms: [
        .iOS(.v27),
        .macOS(.v27)
    ],
    products: [
        .library(name: "StationhouseKit", targets: ["StationhouseKit"]),
        .executable(name: "stationhouse-collector", targets: ["StationhouseCollector"])
    ],
    targets: [
        .target(
            name: "StationhouseKit",
            path: "Sources/StationhouseKit",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "StationhouseCollector",
            dependencies: ["StationhouseKit"],
            path: "Sources/StationhouseCollector",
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
