// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Cue",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "0.9.0")
    ],
    targets: [
        .executableTarget(
            name: "Cue",
            dependencies: [
                .product(name: "WhisperKit", package: "WhisperKit")
            ],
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
