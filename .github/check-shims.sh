#!/bin/sh
set -eu

cargo clippy -p ring --all-features -- --deny warnings
features=$(cargo metadata --format-version 1 --no-deps |
    jq -er '.packages[] | select(.name == "aws-lc-rs") | .features | del(.fips) | keys | join(",")')
cargo clippy -p aws-lc-rs --features "$features" -- --deny warnings

if output=$(cargo check -p aws-lc-rs --features fips 2>&1); then
    echo 'aws-lc-rs unexpectedly compiled with fips enabled' >&2
    exit 1
fi
if ! printf '%s\n' "$output" | grep -Fq 'error: rind-aws-lc-rs does not support FIPS'; then
    printf '%s\n' "$output" >&2
    exit 1
fi
