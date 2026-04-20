// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DotaAlerts",
    platforms: [
        .macOS(.v13),
    ],
    targets: [
        .target(
            name: "DotaAlertsLib",
            path: "Sources/DotaAlerts",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .executableTarget(
            name: "DotaAlerts",
            dependencies: ["DotaAlertsLib"],
            path: "Sources/App",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "DotaAlertsTests",
            dependencies: ["DotaAlertsLib"],
            path: "Tests/DotaAlertsTests",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
