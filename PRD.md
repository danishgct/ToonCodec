# Implement ToonCodec: A Native Swift Serialization Library

## 1. Role and objective

Act as a principal Swift engineer with expertise in serialization, compiler design, parsing, Swift Package Manager, performance optimization, and open-source library development.

Design and implement a production-ready, lightweight, native Swift library named **ToonCodec** that provides bidirectional, semantically lossless conversion between JSON and TOON (Token-Oriented Object Notation).

- Package name: `ToonCodec`
- Repository name: `swift-toon-codec`
- Module name: `ToonCodec`
- License: MIT
- External runtime dependencies: Zero

The library must be suitable for production applications, backend services, and LLM integrations.

## 2. Specification and research

Before writing implementation code, thoroughly review the following authoritative resources:

- Official documentation: https://toonformat.dev/
- Official specification: https://github.com/toon-format/spec
- Specification document: https://github.com/toon-format/spec/blob/main/SPEC.md
- Reference implementation: https://github.com/toon-format/toon
- Conformance fixtures: https://github.com/toon-format/spec/tree/main/tests
- Swift documentation: https://www.swift.org/documentation/

Target TOON specification v4.4, or a newer stable version if available.

Pin the selected specification version and corresponding test fixtures to an immutable release tag or commit.

Create a specification compliance matrix mapping every mandatory requirement to its implementation and corresponding test cases.

Treat the official specification as the source of truth. Do not invent syntax, infer undocumented behavior, or blindly translate the TypeScript implementation into Swift.

## 3. Technical requirements

- Use the latest stable Swift toolchain.
- Use Swift 6 language mode and complete concurrency safety.
- Use Swift Package Manager.
- Use modern Swift APIs and language features.
- Use Swift Testing for automated testing.
- Support iOS, macOS, iPadOS, watchOS, tvOS, visionOS, Linux, and Windows where technically feasible.
- Avoid unnecessary platform-specific APIs.
- Prefer value types and immutable data structures.
- Ensure appropriate public types conform to `Sendable`.
- Do not use `@unchecked Sendable` to bypass concurrency safety.
- Do not introduce unnecessary asynchronous APIs for synchronous CPU-bound operations.
- Avoid third-party runtime dependencies.
- Explicitly document minimum supported platform and toolchain versions.

## 4. Architecture and engineering principles

Strictly follow:

- Single Responsibility Principle.
- SOLID principles.
- Protocol-oriented programming where meaningful.
- Composition over inheritance.
- Dependency inversion where justified.
- Separation of concerns.
- High cohesion and low coupling.
- Minimal public API surface.
- Appropriate Swift access control.
- Progressive disclosure of implementation complexity.

Separate parsing, encoding, decoding, validation, formatting, and JSON interoperability into independent components.

Avoid:

- God objects.
- Unnecessary design patterns and abstractions.
- Singleton-based architecture.
- Global mutable state.
- Force unwrapping.
- Unnecessary type erasure.
- Silent error suppression.
- Duplicated business logic.
- Premature optimization.

## 5. Functional requirements

Implement the following capabilities:

### JSON to TOON

- Convert JSON strings to TOON.
- Convert UTF-8 JSON `Data` to TOON.
- Support every JSON root value.
- Preserve nested structures and primitive types.
- Generate specification-compliant output.
- Produce deterministic output for equivalent ordered input and identical configuration.

### TOON to JSON

- Convert TOON strings to JSON.
- Accept UTF-8 TOON `Data`.
- Support compact and pretty-printed JSON output.
- Preserve JSON value types and semantic content.
- Validate malformed TOON input.
- Provide precise parsing diagnostics.

### Native Swift Codable integration

Provide dedicated `TOONEncoder` and `TOONDecoder` types with APIs consistent with Foundation's `JSONEncoder` and `JSONDecoder`.

Support:

- `Encodable`
- `Decodable`
- `Codable`
- Nested models
- Collections
- Optional values
- Custom coding keys
- Custom encoding and decoding implementations
- Configurable date and data handling
- Configurable key encoding and decoding strategies
- Coding paths and user information where appropriate

Use a shared internal value representation so that JSON conversion and Codable integration reuse the same TOON processing engine.

If Foundation-based JSON bridging is used initially, explicitly document its limitations and ensure it does not compromise specification compliance.

## 6. Proposed public API

Design a minimal, intuitive API similar to:

```swift
import ToonCodec
import Foundation

let toon = try ToonCodec.encode(json: jsonData)

let jsonData = try ToonCodec.decode(toon: toon)
```

Support string-based conversion:

```swift
let toon = try ToonCodec.encode(json: jsonString)

let json = try ToonCodec.decodeToJSONString(toon: toon)
```

Support native Swift models:

```swift
struct User: Codable, Sendable {
    let id: Int
    let name: String
    let isActive: Bool
}

let user = User(
    id: 1,
    name: "Danish",
    isActive: true
)

let toon = try TOONEncoder().encode(user)

let decodedUser = try TOONDecoder().decode(
    User.self,
    from: toon
)
```

Provide configuration types where needed:

```swift
TOONEncodingOptions
TOONDecodingOptions
JSONOutputOptions
TOONResourceLimits
```

Expose only configuration options justified by the specification or practical interoperability requirements.

Avoid ambiguous overloads that differ only by return type.

Refine the proposed API if necessary to improve Swift API design consistency.

## 7. Internal data model

Implement a strongly typed intermediate JSON-compatible value representation.

The representation must support:

- Null
- Boolean
- String
- Number
- Array
- Object

Preserve object member ordering wherever required by the specification.

Do not represent all numeric values using `Double`, because this can introduce precision loss for large integers and high-precision decimal values.

Design a numeric representation that supports specification-compliant parsing, precision preservation, and canonical number formatting.

Explicitly define handling of duplicate object keys according to the specification and documented JSON interoperability policies.

Distinguish Boolean values from numeric values.

Avoid relying exclusively on `[String: Any]` as the core data model.

## 8. TOON specification coverage

Implement all applicable encoder, decoder, and validator requirements, including:

- Root forms.
- Primitive values.
- Nested objects.
- Empty objects and arrays.
- Primitive arrays.
- Tabular arrays.
- Expanded list forms.
- Keyed tabular objects.
- Array length declarations.
- Field declarations.
- Delimiter handling and scoping.
- Indentation rules.
- String quoting and escaping.
- Unicode handling.
- Canonical number formatting.
- Comment handling.
- Key folding and path expansion, where supported.
- Strict validation behavior.

Use the selected specification version to determine the precise syntax and behavior of each feature.

Do not claim full compliance until all applicable mandatory conformance fixtures pass.

## 9. Suggested project structure

```text
swift-toon-codec/
├── Package.swift
├── README.md
├── LICENSE
├── CHANGELOG.md
├── CONTRIBUTING.md
├── SECURITY.md
├── Sources/
│   └── ToonCodec/
│       ├── Public/
│       │   ├── ToonCodec.swift
│       │   ├── TOONEncoder.swift
│       │   └── TOONDecoder.swift
│       ├── Core/
│       │   ├── JSONValue.swift
│       │   ├── JSONNumber.swift
│       │   └── OrderedObject.swift
│       ├── Encoding/
│       ├── Decoding/
│       ├── Parsing/
│       ├── Formatting/
│       ├── Interoperability/
│       ├── Validation/
│       ├── Configuration/
│       ├── Errors/
│       └── Documentation.docc/
├── Tests/
│   └── ToonCodecTests/
│       ├── Encoding/
│       ├── Decoding/
│       ├── Codable/
│       ├── Conformance/
│       ├── RoundTrip/
│       ├── Security/
│       ├── Performance/
│       └── Fixtures/
├── Examples/
├── Benchmarks/
├── Documentation/
└── .github/
    └── workflows/
```

Treat this structure as a starting point. Introduce files and components only when they have a clear responsibility.

## 10. Error handling

Implement strongly typed, actionable error handling.

Errors should provide relevant contextual information:

- Error category.
- Line number.
- Column number.
- Coding path.
- Expected value or structure.
- Actual value or structure.
- Human-readable explanation.

Cover invalid syntax, indentation errors, unsupported values, malformed headers, invalid escape sequences, count mismatches, numeric conversion failures, and resource-limit violations.

Distinguish invalid input from internal implementation failures.

Never silently discard, truncate, or replace input data.

## 11. Security and reliability

Treat all JSON and TOON input as untrusted.

Implement appropriate configurable limits for:

- Input size.
- Output size.
- Maximum nesting depth.
- Collection size.
- String length.
- Declared array lengths.
- Numeric representation size.

Protect against:

- Stack overflow.
- Unbounded recursion.
- Memory exhaustion.
- Excessive allocation.
- Integer overflow.
- Malformed UTF-8.
- Algorithmic complexity attacks.
- Denial-of-service inputs.

Do not allocate memory solely based on untrusted declared array lengths.

Ensure resource limits produce explicit errors rather than silently altering data.

Do not log sensitive payloads or introduce telemetry, analytics, or network calls into the runtime library.

## 12. Performance requirements

Design for efficient processing of small and large payloads.

- Minimize unnecessary string and data copies.
- Avoid repeated traversal of the same input.
- Prefer efficient UTF-8 processing when appropriate.
- Minimize temporary allocations.
- Avoid repeated string concatenation in hot paths.
- Avoid unnecessary intermediate serialization.
- Prefer predictable algorithmic complexity.
- Keep implementation readable and maintainable.

Benchmark encoding and decoding using:

- Small payloads.
- Medium payloads.
- Large datasets.
- Deeply nested structures.
- Uniform tabular datasets.
- Mixed arrays.
- Unicode-heavy content.

Measure throughput, execution time, memory consumption, and output size.

Compare results against Foundation JSON processing and, where practical, the official TOON reference implementation.

Do not claim performance improvements without reproducible benchmark evidence.

Do not claim that TOON always reduces LLM tokens. Token savings depend on payload structure and tokenizer.

## 13. Testing strategy

Use Swift Testing with `@Test`, `@Suite`, parameterized tests, `#expect`, and `#require`.

Implement:

1. Unit tests.
2. Integration tests.
3. Official specification conformance tests.
4. JSON-to-TOON round-trip tests.
5. TOON-to-JSON round-trip tests.
6. Codable integration tests.
7. Property-based or deterministic randomized tests.
8. Malformed input tests.
9. Security and resource-limit tests.
10. Unicode and numeric precision tests.
11. Cross-platform compatibility tests.
12. Performance benchmarks.
13. Regression tests.

Consume the official language-agnostic conformance fixtures without rewriting expected outputs to match the implementation.

Validate both directions:

```text
JSON → TOON → JSON
TOON → JSON → TOON
```

For JSON round trips, verify semantic equivalence and numeric precision rather than whitespace or byte-for-byte equality.

For TOON round trips, verify canonical output or semantic equivalence according to the specification.

Cross-check representative inputs and outputs against the official reference implementation.

Target at least 95% line coverage for core encoding and decoding components.

Treat specification compliance and meaningful behavioral coverage as more important than coverage percentages alone.

## 14. Documentation

Provide comprehensive DocC documentation and a professional README.

Include:

- Library overview.
- Motivation and use cases.
- Installation using Swift Package Manager.
- Quick-start examples.
- Complete public API documentation.
- Codable integration examples.
- Encoding and decoding configuration.
- Supported platforms.
- Supported specification version.
- Specification compliance matrix.
- Error handling examples.
- Security considerations.
- Performance benchmarks.
- Known limitations.
- Migration guidance.
- Contribution guidelines.
- MIT license.

Clearly distinguish stable, experimental, and unsupported functionality.

Include practical examples demonstrating structured data conversion for LLM applications.

## 15. CI/CD and release engineering

Configure GitHub Actions for:

- Debug and release builds.
- Swift Testing execution.
- Official conformance fixture validation.
- Code coverage.
- Cross-platform testing.
- Swift formatting validation.
- Documentation validation.
- Release artifact generation where appropriate.

Use the official `swift-format` tooling where supported.

Apply semantic versioning.

Pin CI dependencies securely and minimize workflow permissions.

Prepare the package for discovery through Swift Package Index.

Review the licensing requirements of the specification, reference implementation, and imported test fixtures. Preserve required attribution and notices.

Do not publish, push, or create releases without explicit authorization.

## 16. Implementation workflow

Execute the project in the following phases.

**Phase 1: Research and architecture**

- Study the official specification.
- Inspect the reference implementation.
- Define the architecture.
- Design the public API.
- Create the compliance matrix.
- Identify security and compatibility risks.

**Phase 2: Core foundation**

- Initialize the Swift package.
- Implement the intermediate value model.
- Implement numeric representation.
- Implement configuration types.
- Implement error types.
- Implement JSON interoperability.

**Phase 3: TOON encoder**

- Implement specification-compliant serialization.
- Implement formatting and escaping.
- Implement tabular and expanded representations.
- Run encoder conformance tests.

**Phase 4: TOON decoder**

- Implement lexical analysis and parsing as appropriate.
- Implement structural validation.
- Implement decoding and diagnostics.
- Run decoder conformance tests.

**Phase 5: Codable integration**

- Implement `TOONEncoder`.
- Implement `TOONDecoder`.
- Validate complex Swift models and custom coding behavior.

**Phase 6: Quality and security**

- Execute the complete test suite.
- Perform differential testing.
- Test malformed and adversarial inputs.
- Audit concurrency safety.
- Benchmark and optimize verified bottlenecks.

**Phase 7: Documentation and release preparation**

- Complete documentation.
- Configure CI/CD.
- Validate public APIs.
- Prepare release notes.
- Conduct a final engineering review.

## 17. Definition of done

The implementation is complete only when:

- The package builds successfully in debug and release configurations.
- All mandatory applicable official conformance fixtures pass.
- JSON and TOON round-trip tests pass.
- Codable integration tests pass.
- Numeric precision is preserved according to the specification.
- No known critical security issues remain.
- Swift concurrency checks pass.
- No unexplained compiler warnings remain.
- Supported platform claims are backed by actual testing.
- Performance benchmarks are reproducible.
- Documentation and examples are accurate.
- Runtime dependencies remain zero.
- Public API design is consistent with Swift conventions.

## 18. Execution instructions

First inspect the existing repository and available Swift toolchain.

Produce a concise architecture plan and implementation checklist, then proceed with implementation.

Work incrementally. After each phase, build the package, run relevant tests, and resolve failures before continuing.

Do not stop after generating scaffolding, sample code, or pseudocode.

Implement the complete working library.

Do not leave placeholder implementations, disabled tests, or unresolved TODOs in critical paths.

Make reasonable engineering decisions independently and document their trade-offs.

At completion, provide:

- Architecture summary.
- Implemented functionality.
- Final public API.
- Specification compliance report.
- Test execution results.
- Code coverage results.
- Performance measurements.
- Security review findings.
- Supported platform matrix.
- Known limitations.
- Release readiness assessment.

Report only results that have actually been verified. Explicitly distinguish untested functionality from verified functionality.
