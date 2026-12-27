# Processing untrusted input

Bound the resources that a document can use.

## Overview

``TOONResourceLimits`` limits the size, nesting and number of values in a document. A document that exceeds a limit
fails with ``TOONError/Category/resourceLimitExceeded``; it is never truncated. The defaults accept large documents, so
choose lower limits for a service that accepts input from strangers:

```swift
let limits = TOONResourceLimits(
    maximumInputBytes: 1 << 20,
    maximumOutputBytes: 4 << 20,
    maximumNestingDepth: 32,
    maximumCollectionCount: 10_000,
    maximumValueCount: 100_000
)
let json = try ToonCodec.decode(toon: body, options: .init(limits: limits))
```

Keep ``TOONDecodingOptions/isStrict`` enabled. Non-strict decoding ignores wrong lengths and lets later duplicate keys
replace earlier ones, which can hide manipulated data.

``TOONError`` messages quote up to 40 characters of the input, and ``TOONError/path`` holds whole keys. Consider this before you log them.
