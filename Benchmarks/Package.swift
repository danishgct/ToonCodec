// swift-tools-version: 6.4

import PackageDescription

// A separate package, so that dependents of ToonCodec never resolve or build these tools.
let package = Package(
    name: "Benchmarks",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "ToonCodec", path: "..")],
    targets: [
        .executableTarget(
            name: "toon-benchmark", dependencies: [.product(name: "ToonCodec", package: "ToonCodec")]),
        .executableTarget(
            name: "toon-differential", dependencies: [.product(name: "ToonCodec", package: "ToonCodec")]),
    ],
    swiftLanguageModes: [.v6]
)
