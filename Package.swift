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
        .library(name: "StationhouseUI", targets: ["StationhouseUI"]),
        .executable(name: "stationhouse-collector", targets: ["StationhouseCollector"]),
        .executable(name: "StationhouseApp", targets: ["StationhouseApp"])
    ],
    targets: [
        .target(
            name: "StationhouseKit",
            path: "Sources/StationhouseKit",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "StationhouseUI",
            dependencies: ["StationhouseKit"],
            path: "Sources/StationhouseUI",
            resources: [.copy("Resources/oui.csv")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "StationhouseCollector",
            dependencies: ["StationhouseKit"],
            path: "Sources/StationhouseCollector",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "StationhouseApp",
            dependencies: ["StationhouseKit", "StationhouseUI"],
            path: "Sources/StationhouseApp",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "StationhouseKitTests",
            dependencies: ["StationhouseKit"],
            path: "Tests/StationhouseKitTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "StationhouseUITests",
            dependencies: ["StationhouseKit", "StationhouseUI"],
            path: "Tests/StationhouseUITests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
