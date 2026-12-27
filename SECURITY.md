# Security

## Reporting a vulnerability

Report vulnerabilities privately through **Security → Report a vulnerability** on the GitHub repository. Please do not
open a public issue. Only the latest version receives fixes.

## Threat model

JSON and TOON input is untrusted. A document should never be able to crash the process, exhaust memory beyond what the
configured limits permit, or decode to something other than what the specification says.

| Threat | Mitigation |
| --- | --- |
| Stack overflow from nesting | Depth is limited to 64 by default and never more than 256. Tests run both on small stacks. |
| Allocation from a declared length | Declared lengths are only compared with the actual count. |
| Small documents that expand | `maximumValueCount` bounds the values built. Nested field groups can otherwise multiply them. |
| Hash flooding | Swift's `Hasher` is randomly seeded. |
| Numbers with huge exponents | Numbers stay in decimal form; exponents beyond ±10⁹ are rejected. |
| Ill-formed UTF-8 | Rejected with its position; never replaced with U+FFFD. |
| Truncated or injected rows | Strict mode, the default, checks every declared length and row width. |

## What callers must consider

- The default limits suit trusted-size documents. Peak memory can reach many times the input size, so lower the limits
  for public endpoints.
- Encoding checks uniformity at each nesting level, so its worst case is proportional to size × depth.
- Debug builds use more stack. Raise `maximumNestingDepth` above the default only on threads with enough stack, as its
  documentation describes.
- Custom `Codable` implementations run on the same stack and can recurse by themselves.
- Decoded strings can contain control characters. Escape them before showing them in terminals or markup.
- `TOONError` messages quote short parts of the input, and `path` holds whole keys.
