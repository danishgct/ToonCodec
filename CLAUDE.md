# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

ToonCodec is a dependency-free Swift library that converts between JSON and TOON (Token-Oriented Object Notation) and
encodes `Codable` types as TOON. It targets TOON specification 4.4; `PRD.md` holds the product requirements. The
[specification](https://github.com/toon-format/spec/blob/v4.4.0/SPEC.md), not the reference implementation, is the
source of truth, and code comments cite its sections as `§n`.

## Commands

```sh
swift build
swift test
swift test --filter CodableTests                # one suite
swift test --filter CodableTests/keyStrategies  # one test
swift test -c release -Xswiftc -enable-testing  # tests use @testable, so release needs the flag
swift format lint --strict --recursive Package.swift Sources Tests Benchmarks/Package.swift Benchmarks/Sources Examples/Package.swift Examples/Sources
Scripts/verify-fixtures.sh                      # conformance fixtures are unmodified
swift run --package-path Benchmarks -c release toon-benchmark
```

After changing parsing or formatting, compare with the reference implementation. The npm package goes outside the repo:

```sh
npm install --prefix /tmp/toon-reference --ignore-scripts @toon-format/toon@4.4.0
node Scripts/differential.mjs /tmp/toon-reference 40000 <seed>
```

## Architecture

Everything meets in one internal model, `JSONValue` (`Core/`):

```text
JSON text ── JSONParser ──┐               ┌── TOONEmitter ── TOON text
Encodable ─ ValueEncoder ─┼─► JSONValue ──┤
TOON text ── TOONParser ──┘               └── JSONWriter ─── JSON text, or ValueDecoder ─ Decodable
```

- **Text is processed as `[UInt8]`**, never as `Character`. A combining mark after a delimiter would change the
  `Character`, but TOON matches single scalars.
- **Strings compare with `hasSameScalars`**, not `==`, because Swift's `==` merges canonically equivalent keys.
- **`JSONNumber` is an exact, normalized decimal.** Do not route numbers through `Double`.
- **Parsing is layered:** `LineReader` (indentation, comments, blank lines) → `TokenScanner` (quotes, structure) →
  `HeaderParser` / `TokenParser` → `TOONParser` (scopes and depth). The comment on `TOONParser` explains how content
  depth and base depth implement the non-strict indentation recovery.
- **`TableShape` decides** whether an array or object can be a table; `TOONEmitter` picks the form from that and the
  position. There are no format preferences.
- **Errors** carry a byte offset while they propagate, and gain path components on the way. `located(in:)` turns the
  offset into a line and column at the entry point.

## Constraints that are easy to break

- **Stack use.** Parsers and emitters are recursive and must handle the default depth on 512 KiB stacks in debug
  builds. That is why `TOONError` and `Header` store their fields behind a reference. Run `ResourceLimitTests` in both
  debug and release after touching recursive functions.
- **`Int` has 32 bits on watchOS devices**, and only a device build shows it:
  `xcodebuild build -scheme ToonCodec -destination "generic/platform=watchOS"`.
- **Every container and value a parser creates goes through `ResourceMeter`.**
- **`#expect` cannot call mutating methods.** Assign the result to a constant first.
- `Benchmarks/` and `Examples/` are separate packages, so that dependents never build them.
