# Contributing

The [TOON specification](https://github.com/toon-format/spec/blob/v4.4.0/SPEC.md) is the source of truth. If the
reference implementation differs from it, follow the specification and record the difference in
`Documentation/Compliance.md`.

Before you open a pull request:

```sh
swift format lint --strict --recursive Package.swift Sources Tests Benchmarks/Package.swift Benchmarks/Sources Examples/Package.swift Examples/Sources
swift test
swift test -c release -Xswiftc -enable-testing
```

If you change parsing or formatting, also compare with the reference implementation, using several seeds:

```sh
npm install --prefix /tmp/toon-reference --ignore-scripts @toon-format/toon@4.4.0
node Scripts/differential.mjs /tmp/toon-reference 40000 1
```

- Never edit the files in `Tests/ToonCodecTests/Fixtures`. `Scripts/verify-fixtures.sh` checks them.
- Add a regression test for each fixed bug.
- The library must not gain dependencies, use `@unchecked Sendable`, or discard data without an error.
- If you change recursive parsing or encoding, run `ResourceLimitTests` in both configurations. Larger stack frames
  lower the nesting depth that is safe.

To support a new specification version, replace the fixtures from its release tag, and update the commit in
`SOURCE.md` and `verify-fixtures.sh`, `ToonCodec.specificationVersion`, and the compliance matrix.
