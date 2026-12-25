#!/usr/bin/env bash
# Lint both examples, and run the binary one, against this checkout's shims in
# place of the git URLs their manifests patch in. The two run concurrently.
#
# Usage: sh/check-examples.sh
set -euo pipefail

cd "$(dirname "$0")/.."
root=$PWD

# A [patch] given by --config replaces the manifest's for the same crate.
patch=(
    --config "patch.crates-io.ring.path=\"$root/ring\""
    --config "patch.crates-io.aws-lc-rs.path=\"$root/aws-lc-rs\""
)

# Cargo only warns about an unused patch, so check what resolved.
check_resolved() {
    local found
    found=$(cargo metadata "${patch[@]}" --format-version 1 |
        jq -r '.packages[] | select(.name | IN("ring", "aws-lc-rs", "aws-lc-sys", "aws-lc-fips-sys")) | "\(.name) \(.source)"' | sort)
    if [[ "$found" != $'aws-lc-rs null\nring null' ]]; then
        printf 'error: %s: expected only the local shims, got:\n%s\n' "$PWD" "$found" >&2
        return 1
    fi
}

# Each example starts from a fresh lockfile, as an earlier one can pin old crates.
binary() (
    set -e
    cd "$root/examples/binary-workspace"
    cargo fmt --all --check
    cargo generate-lockfile "${patch[@]}"
    check_resolved
    cargo clippy "${patch[@]}" --workspace -- --deny warnings
    cargo run "${patch[@]}"
)

# Its .cargo/config.toml, found from the working directory, targets the browser.
wasm() (
    set -e
    cd "$root/examples/wasm-browser"
    cargo fmt --all --check
    cargo generate-lockfile "${patch[@]}"
    check_resolved
    cargo clippy "${patch[@]}" -- --deny warnings
)

binary &
binary_pid=$!
wasm &
wasm_pid=$!

status=0
wait "$binary_pid" || status=1
wait "$wasm_pid" || status=1
exit "$status"
