# Changelog

This project follows [Semantic Versioning](https://semver.org).

## Unreleased

Initial implementation of TOON specification 4.4:

- `ToonCodec` converts between JSON and TOON, and validates TOON.
- `TOONEncoder` and `TOONDecoder` support `Codable` types.
- Configurable resource limits, and errors with a line, column and path.

- Enforce nesting for Codable containers, including custom nested containers and implicit empty objects.
- Bound serialized output before appending bytes, and count empty root containers toward decoding limits.
