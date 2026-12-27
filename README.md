# ToonCodec

A native Swift library that converts between JSON and [TOON](https://toonformat.dev) (Token-Oriented Object
Notation), and encodes and decodes `Codable` types as TOON. It implements TOON specification **4.4** and has no
dependencies.

```text
[2]{id,name,isActive}:          [{"id":1,"name":"Ada","isActive":true},
  1,Ada,true              ⇄      {"id":2,"name":"Bob","isActive":false}]
  2,Bob,false
```

TOON declares the fields of uniform arrays once instead of repeating them in every element. That suits LLM
prompts with tabular data. It does not always save tokens: deeply nested or irregular data can be *longer* than
compact JSON (see [Performance](#performance)). Measure with your data and tokenizer.

## Installation

There is no tagged release yet, so depend on a branch or revision:

```swift
dependencies: [
    .package(url: "https://github.com/danishgct/ToonCodec.git", branch: "main")
],
targets: [
    .target(name: "MyApp", dependencies: [.product(name: "ToonCodec", package: "ToonCodec")])
]
```

## Quick start

### JSON and TOON

```swift
import Foundation
import ToonCodec

let toon = try ToonCodec.encode(json: #"{"tags":["admin","ops"]}"#)   // tags[2]: admin,ops
let json = try ToonCodec.decodeToJSONString(toon: toon)               // {"tags":["admin","ops"]}
let data = try ToonCodec.decode(toon: toon, output: .pretty)          // UTF-8 `Data`
try ToonCodec.validate(toon: toon)                                    // throws if invalid
```

Every function accepts a `String` or UTF-8 `Data`.

### Swift models

```swift
struct User: Codable {
    let id: Int
    let name: String
    let isActive: Bool
}

let toon = try TOONEncoder().encode([User(id: 1, name: "Danish", isActive: true)])
let users = try TOONDecoder().decode([User].self, from: toon)
```

The coders have the strategies you know from `JSONEncoder` and `JSONDecoder`. They are value types, so declare
them with `var` to configure them:

```swift
var encoder = TOONEncoder(options: .init(delimiter: .tab))
encoder.dateEncodingStrategy = .iso8601
encoder.keyEncodingStrategy = .convertToSnakeCase
```

### LLM prompts

```swift
let prompt = """
    Orders are in TOON format: a header gives the length and field names, then one row follows per order.

    \(try TOONEncoder().encode(["orders": orders]))

    Which orders are overdue?
    """
```

When a model *writes* TOON, decode it strictly (the default). The declared lengths then reveal truncated output.
[`Examples/`](Examples) has a complete program that does both.

## Configuration

| Type | Options |
| --- | --- |
| `TOONEncodingOptions` | `indentSize` (2), `delimiter` (`.comma`), `duplicateJSONKeys` (`.reject`), `limits` |
| `TOONDecodingOptions` | `indentSize` (2), `isStrict` (`true`), `limits` |
| `JSONOutputOptions` | `layout`: `.compact` or `.pretty(indentSize:)` |
| `TOONResourceLimits` | See [Security](#security) |

`isStrict: false` enables exactly the five recoveries of TOON §14.4. Some of them discard data without notice: for
example, the last of several duplicate keys wins.

## Errors

`ToonCodec` functions throw `TOONError`, declared with typed throws:

```swift
do {
    _ = try ToonCodec.decode(toon: "users[3]{id}:\n  1\n  2")
} catch {
    error.category   // .countMismatch
    error.line       // 1
    error.path       // ["users"]
    print(error)     // The declared length does not match the content (expected 3 rows, found 2)
                     // at line 1, column 1 in users
}
```

`TOONDecoder` throws `TOONError` if the document is invalid, and the standard `DecodingError` if a valid document does
not match the type.

## Behavior to know about

- **Numbers are exact.** JSON ↔ TOON conversion never goes through `Double`, so large integers and long decimals keep
  every digit. They are written in canonical form, so `1.50` becomes `1.5`. Exponents beyond ±10⁹ are an error.
- **Decoding never rounds to fit.** If a number does not fit an integer type or `Decimal`, or overflows `Double`,
  `TOONDecoder` throws.
- **Tables adopt the key order of their first element.** This is a rule of TOON (§2). Order is preserved elsewhere.
- **Duplicate keys in JSON are errors** unless you choose `.keepLast`.
- **NaN and the infinities encode as `null`** by default, because TOON §3 requires it. `JSONEncoder` throws instead.
- **Dictionaries are written in sorted key order**, because Swift's order changes with each run. A `Set` still has no
  fixed order.
- **Keys compare by Unicode scalars.** `"é"` and `"e\u{301}"` are different keys, though Swift strings call them equal.
- **The module and its main type share the name `ToonCodec`.** Swift cannot then resolve names qualified with the
  module, such as `ToonCodec.TOONError`. Write `TOONError`.

## Security

Input is treated as untrusted. The parsers check these limits and throw when one is exceeded; they never truncate:

| Limit | Default |
| --- | --- |
| Input / output size | 64 MiB / 256 MiB |
| Nesting depth | 64 (at most 256) |
| Elements in a collection | 1,000,000 |
| Values in a document | 10,000,000 |
| String / number length | 16 MiB / 1,024 bytes |
| Declared length | none, because it never causes allocation |

Lower them for services that accept untrusted documents. The library performs no logging, networking or telemetry.
`TOONError` messages quote up to 40 characters of the input, and its `path` holds whole keys. See [SECURITY.md](SECURITY.md).

## Platforms

Building requires Swift 6.4. "Tested" means that the full test suite passed there.

| Platform | Minimum | Status |
| --- | --- | --- |
| macOS | 13 | Tested on 27.3 |
| iOS, iPadOS | 16 | Tested on the iOS 27.3 simulator (iPhone) |
| tvOS | 16 | Tested on the 27.3 simulator |
| watchOS | 9 | Tested on the 27.3 simulator; 32-bit devices are only known to build |
| visionOS | 1 | Tested on the 27.3 simulator |
| Linux | – | **Not tested yet.** CI is configured to test it |
| Windows | – | **Not tested** |

Older OS versions down to the minimum are enforced by the compiler, but have not been run. `Int128` and `UInt128`
require macOS 15, iOS 18, tvOS 18, watchOS 11 or visionOS 2.

## Conformance

All 564 official fixtures for specification 4.4 pass, unmodified. Random and mutated documents are also compared with
the reference implementation. [Documentation/Compliance.md](Documentation/Compliance.md) maps each requirement to code
and tests. Key folding and path expansion are not part of TOON 4.4, so they are not supported.

## Performance

Measured on an Apple M5 Pro with macOS 27.3 and Swift 6.4.4, as the fastest of repeated runs. Times are microseconds
per document.

| Document | JSON bytes | TOON bytes | JSON → TOON | TOON → JSON | `JSONSerialization`¹ |
| --- | ---: | ---: | ---: | ---: | ---: |
| Small object | 79 | 66 | 1.0 | 1.0 | 1.5 |
| Table, 100 rows | 8,556 | 4,291 | 75 | 40 | 91 |
| Table, 20,000 rows | 1,882,404 | 1,022,441 | 15,948 | 8,547 | 19,693 |
| 60 nested levels | 2,234 | 12,028 | 32 | 36 | 30 |
| Mixed array, 5,000 | 85,141 | 107,647 | 859 | 1,007 | 1,555 |
| Unicode text, 5,000 | 367,781 | 297,796 | 2,248 | 1,656 | 3,024 |

¹ Parsing plus serialization, the closest equivalent work in Foundation.

The `Codable` coders are slower than Foundation's. For 20,000 records, `TOONEncoder` took 25.7 ms and `JSONEncoder`
18.3 ms; `TOONDecoder` took 20.8 ms and `JSONDecoder` 17.1 ms.

Reproduce with `swift run --package-path Benchmarks -c release toon-benchmark`.

## Stability

The library is pre-1.0. The API can change in minor versions until 1.0, and every change is listed in
[CHANGELOG.md](CHANGELOG.md). No part is marked experimental.

To move from `JSONEncoder` and `JSONDecoder`, replace the types and check the list
[above](#behavior-to-know-about). `outputFormatting` has no equivalent, `encode` returns a `String` rather than `Data`,
and `.formatted(DateFormatter)` is replaced by `.custom`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE). The conformance fixtures are © Johann Schopplich, also under the
[MIT license](Tests/ToonCodecTests/Fixtures/toon-spec-v4.4.0/LICENSE), and are not part of the library product.
