# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Status

This is a Swift package that is still the unmodified Xcode/SwiftPM template: the library contains only a placeholder `hello()` and the test target one empty test. There is no codec implementation or architecture yet.

## Layout

The package lives in `swift-toon-codec/`, not at the git root. The initial commit had a `ToonCodec` package at the root; it was replaced by this one.

Names differ by context:

- Package and library product: `swift-toon-codec` (what dependents reference in their `Package.swift`)
- Target and module: `swift_toon_codec` (what code imports)
- Test target: `swift_toon_codecTests`

## Commands

Run from `swift-toon-codec/`:

```sh
swift build
swift test
swift test --filter swift_toon_codecTests.example   # single test: <test target>.<test function>
```

No linter or formatter is configured.

## Toolchain

- `swift-tools-version` is 6.4, so older toolchains can't build the package. Targets use the Swift 6 language mode by default, with strict concurrency checking.
- Both targets enable the `ApproachableConcurrency` upcoming feature; add the same `swiftSettings` to any new target.
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`), not XCTest. `swift test` also prints an XCTest summary saying "Executed 0 tests", which is expected; the Swift Testing results follow it.
