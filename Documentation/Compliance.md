# TOON 4.4 compliance

Target: [`toon-format/spec`](https://github.com/toon-format/spec) tag `v4.4.0`, commit
`d09c3d33e37389345a74bd96981eb96dd9be6c5e`.

Paths are relative to `Sources/ToonCodec`. *Fixtures* are the official files under
`Tests/ToonCodecTests/Fixtures/toon-spec-v4.4.0`, run by `ConformanceTests`. All 564 pass.

## Encoder (§13.1)

| Requirement | § | Implementation | Tests |
| --- | --- | --- | --- |
| UTF-8 output, LF line endings | 1.2 | `Encoding/TOONEmitter` | `outputHasNoStrayWhitespace` |
| Consistent indentation, no tabs | 12 | `TOONEmitter.startLine` | `encode/whitespace` |
| Only the listed escapes | 7.1 | `Formatting/TOONTextFormatter.appendQuoted` | `encode/primitives` |
| Document delimiter in every header | 11.1 | `TOONEmitter.appendHeader` | `encode/delimiters` |
| Quote strings | 7.2 | `TOONTextFormatter.needsQuotes` | `encode/primitives`, `encode/delimiters`, `jsonToTOONToJSON` |
| Quote exactly the keys that need it | 7.3 | `TOONTextFormatter.isUnquotedKey` | `encode/objects` |
| Form follows shape and position | 1.4, 9 | `Encoding/TableShape`, `TOONEmitter.emitArray` | `encode/arrays-*`, `encode/objects-keyed` |
| Lengths match content | 6, 9 | `TOONEmitter.appendHeader` | `encode/arrays-*`, strict decoding in `jsonToTOONToJSON` |
| Key order preserved, except in tables | 2 | `Core/OrderedObject` | `encode/objects`, `tablesAdoptTheFirstRowsKeyOrder` |
| Canonical numbers | 2 | `Core/JSONNumber.appendCanonical` | `encode/primitives`, `JSONNumberTests.canonicalForm` |
| Lowercase literals | 2 | `TOONTextFormatter.append(primitive:)` | `encode/primitives` |
| NaN and infinities become `null` | 3 | `Codable/ValueEncoder.encodeFloatingPoint` | `nonConformingFloatStrategies` |
| Error on unpaired surrogates | 3 | `Interoperability/JSONParser.parseEscape`; Swift strings cannot hold them | `rejectsInvalidStrings` |
| No trailing spaces, blank lines or final newline | 12 | `TOONEmitter` | `outputHasNoStrayWhitespace` |
| No comments | 5.1 | `TOONTextFormatter.needsQuotes` | `outputHasNoStrayWhitespace` |

## Decoder (§13.2)

| Requirement | § | Implementation | Tests |
| --- | --- | --- | --- |
| Line preparation order | 12 | `Parsing/LineReader` | `decode/whitespace`, `decode/blank-lines`, `decode/comments` |
| Only SP and HTAB are whitespace; trim only spaces | 1.2, 12 | `TokenScanner.trimmed` | `decode/whitespace` |
| Headers, keyed headers, nested field groups | 6 | `Parsing/HeaderParser` | `decode/arrays-tabular`, `decode/objects-keyed`, `decode/validation-errors` |
| Every empty-array form | 9.1, 9.2 | `Parsing/TOONParser` | `decode/arrays-primitive`, `decode/arrays-nested` |
| Split on the active delimiter only | 11 | `Parsing/TokenCursor` | `decode/delimiters` |
| Unescaping | 7.1 | `Parsing/TokenParser.quotedString` | `decode/primitives` |
| Types of unquoted tokens | 4 | `TokenParser.value`, `JSONNumber.parse` | `decode/numbers`, `rejectsOtherGrammars` |
| Any unquoted key is accepted | 7.4 | `TokenParser.key` | `decode/objects` |
| No key is special | 15 | `Core/OrderedObject` | `decode/objects` |
| Root forms | 5 | `TOONParser.parseDocument` | `decode/root-form` |
| Every error condition | 14.1–14.3 | `TOONParser`, `HeaderParser` | `decode/validation-errors`, `decode/indentation-errors`, `DiagnosticsTests` |
| Exactly five non-strict recoveries | 14.4 | `isStrict` checks in `Parsing/` | `decode/indentation-errors`, `decode/blank-lines`, `Scripts/differential.mjs` |
| Order preserved | 2 | `Core/OrderedObject` | Every decode fixture is compared in order |
| Ill-formed UTF-8 is an error | 4 | `Validation/UTF8Validation` | `rejectsIllFormedUTF8`, `utf8ValidationMatchesTheStandardLibrary` |

## Validator (§13.3)

`ToonCodec.validate` checks every condition of §14 in strict mode, and that no line has trailing spaces. Test:
`validatesTrailingSpaces`.

## Choices the specification leaves open

| Topic | Choice |
| --- | --- |
| Numeric domain (§2, §4) | Exact decimals with exponents within ±10⁹ and literals of at most `maximumNumberBytes`. Anything else is an error. |
| Exponent form (§2) | Used below 1e-6 and from 1e21, with a lowercase `e` and an explicit sign. |
| Host types (§3) | `Date`, `Data` and floating-point values follow the strategies of `TOONEncoder`. `URL` becomes a string, `Decimal` a number. `Encodable` types use their own encoding. |
| Depth (§15) | `maximumNestingDepth`, 64 by default. |
| Option names (§13) | `indentSize`, `delimiter`, and `isStrict` for `strict`. |
| Duplicate keys in JSON | An error by default; `duplicateJSONKeys: .keepLast` keeps the last value. |

## Differences from the reference implementation

`Scripts/differential.mjs` compared ToonCodec with `@toon-format/toon` 4.4.0 in more than two million conversions. It
found these differences, and no others:

1. In strict mode the reference accepts a field list that repeats an *empty* field name, such as `[1]{"",""}:`. §14.2
   requires an error, which ToonCodec throws.
2. For numbers beyond the range of `Double`, the reference returns a string and ToonCodec the exact number. §4 permits
   both.
3. ToonCodec rejects exponents beyond ±10⁹, which the reference rounds to zero or returns as strings. §4 permits both.

The comparison ignores key order, because JavaScript objects reorder integer-like keys.
