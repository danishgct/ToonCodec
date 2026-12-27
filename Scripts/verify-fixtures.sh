#!/bin/sh
# Verifies that the conformance fixtures are identical to the pinned commit of the TOON specification.
set -eu

commit=d09c3d33e37389345a74bd96981eb96dd9be6c5e
fixtures="$(cd "$(dirname "$0")/.." && pwd)/Tests/ToonCodecTests/Fixtures/toon-spec-v4.4.0"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

git -C "$work" init --quiet
git -C "$work" fetch --quiet --depth 1 https://github.com/toon-format/spec.git "$commit"
git -C "$work" checkout --quiet FETCH_HEAD

diff -r "$work/tests/fixtures/encode" "$fixtures/encode"
diff -r "$work/tests/fixtures/decode" "$fixtures/decode"
diff "$work/LICENSE" "$fixtures/LICENSE"
echo "Fixtures match $commit"
