// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "ToonCodec",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "ToonCodec", targets: ["ToonCodec"])
    ],
    targets: [
        .target(name: "ToonCodec"),
        .testTarget(
            name: "ToonCodecTests",
            dependencies: ["ToonCodec"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
