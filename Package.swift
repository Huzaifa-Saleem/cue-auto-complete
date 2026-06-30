// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Cue",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Cue",
            path: "Sources/Cue",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "CueTests",
            dependencies: ["Cue"],
            path: "Tests/CueTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
