# Getting started

Encode data for a prompt, and decode what a model returns.

## Encode Swift values

Use ``TOONEncoder`` as you would use `JSONEncoder`. Arrays of values with the same primitive fields become tables.

```swift
struct Order: Codable {
    let id: Int
    let customer: String
    let total: Decimal
}

let toon = try TOONEncoder().encode(["orders": orders])
// orders[2]{id,customer,total}:
//   1,Ada,19.99
//   2,Bob,5
```

An optional property that is `nil` is omitted by synthesized `Encodable` conformances. If only some elements omit it,
the array is not uniform and is written as a list, which is longer. To keep the table, encode `nil` explicitly with
`encode(_:forKey:)` instead of `encodeIfPresent(_:forKey:)`.

## Decode a model's reply

Decode replies strictly, which is the default. Each table declares its length, so a reply that was cut off fails with
``TOONError/Category/countMismatch`` instead of decoding to fewer rows.

```swift
do {
    let reply = try TOONDecoder().decode([String: [Order]].self, from: text)
} catch let error as TOONError {
    // The document is invalid. The description can help the model to correct it.
    print(error)
} catch let error as DecodingError {
    // The document is valid, but does not have the expected structure.
}
```

## Choose a delimiter

Strings that contain the delimiter are quoted. If your text has many commas, ``TOONDelimiter/tab`` or
``TOONDelimiter/pipe`` can make the output shorter.

```swift
let encoder = TOONEncoder(options: .init(delimiter: .tab))
```
