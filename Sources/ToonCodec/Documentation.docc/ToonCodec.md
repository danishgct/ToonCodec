# ``ToonCodec``

Convert between JSON and TOON, and encode Swift values as TOON.

## Overview

TOON (Token-Oriented Object Notation) is a text format for the JSON data model. It declares the fields of uniform
arrays once and uses indentation instead of braces, which makes tabular data compact in prompts for language models.

```swift
let toon = try ToonCodec.encode(json: #"[{"id":1,"name":"Ada"},{"id":2,"name":"Bob"}]"#)
// [2]{id,name}:
//   1,Ada
//   2,Bob
```

This library implements version 4.4 of the TOON specification. Conversions keep member order and exact numbers, and
the parsers enforce limits that make them suitable for untrusted input.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:UntrustedInput>

### Converting JSON

- ``ToonCodec/ToonCodec``
- ``JSONOutputOptions``

### Coding Swift values

- ``TOONEncoder``
- ``TOONDecoder``

### Configuration

- ``TOONEncodingOptions``
- ``TOONDecodingOptions``
- ``TOONDelimiter``
- ``TOONResourceLimits``

### Errors

- ``TOONError``
