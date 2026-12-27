// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "Examples",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "ToonCodec", path: "..")],
    targets: [
        .executableTarget(name: "llm-prompt", dependencies: [.product(name: "ToonCodec", package: "ToonCodec")])
    ],
    swiftLanguageModes: [.v6]
)
