#!/usr/bin/env bash
# Check both shims as `just ci` and .github/workflows/build.yml do: lints, feature
# edges, no_std and wasm32 targets, then real consumers patched onto each shim and
# the examples patched onto both.
#
# Needs jq and the x86_64-unknown-none, wasm32-unknown-unknown, and wasm32-wasip2
# Rust targets.
set -euo pipefail

if [[ -n ${CARGO_TARGET_DIR:-} ]]; then
	[[ $CARGO_TARGET_DIR == /* ]] || CARGO_TARGET_DIR="$PWD/$CARGO_TARGET_DIR"
fi

cd "$(dirname "$0")/.."

# Share compiled dependencies across the root workspace, consumer fixtures, and examples.
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}"

# It overrides the dev-tests-only guard this checks.
unset AWS_LC_RS_DEV_TESTS_ONLY

fail() {
	echo "error: $1" >&2
	exit 1
}

# refuses <message> <cargo args>: Cargo must fail, and for the expected reason.
refuses() {
	local message=$1 output
	shift
	if output=$(cargo "$@" 2>&1); then
		fail "\`cargo $*\` unexpectedly succeeded"
	fi
	if [[ $output != *"$message"* ]]; then
		echo "$output" >&2
		fail "\`cargo $*\` failed without \"$message\""
	fi
}

# expect_packages <expected> <metadata> <name>...: the "name source" of every
# resolved package with one of these names, on any target. A path has no source.
expect_packages() {
	local expected=$1 metadata=$2 packages
	shift 2
	packages=$(jq -r '.packages[] | select(IN(.name; $ARGS.positional[])) | "\(.name) \(.source)"' \
		--args "$@" <<<"$metadata")
	[[ $packages == "$expected" ]] || fail "expected only \"$expected\", got: ${packages:-nothing}"
}

echo "== Lints"
# No lockfile is committed, so resolve afresh here and below, as CI does.
cargo generate-lockfile
cargo fmt --all --check
cargo clippy -p ring --all-features -- --deny warnings
features=$(cargo metadata --no-deps --format-version 1 |
	jq -r '.packages[] | select(.name == "aws-lc-rs").features | keys[]')
# The shim refuses fips, checked below.
cargo clippy -p aws-lc-rs --features "$(grep -vx fips <<<"$features" | paste -sd, -)" -- --deny warnings

echo "== Feature edges"
cargo check --workspace --no-default-features
refuses "dev-tests-only feature only allowed for dev profile builds" \
	check -p aws-lc-rs --release --features dev-tests-only
refuses "does not support FIPS" check -p aws-lc-rs --features fips

echo "== Targets"
# Without an OS, getrandom needs a backend named.
RUSTFLAGS='--cfg getrandom_backend="rdrand"' \
	cargo check --workspace --no-default-features --target x86_64-unknown-none
cargo check -p ring --features wasm32_unknown_unknown_js --target wasm32-unknown-unknown
cargo check --workspace --target wasm32-wasip2

echo "== ring consumers"
manifest=tests/consumer/ring/Cargo.toml
cargo generate-lockfile --manifest-path "$manifest"
cargo fmt --check --manifest-path "$manifest"
metadata=$(cargo metadata --format-version 1 --manifest-path "$manifest")
expect_packages "ring null" "$metadata" ring aws-lc-rs aws-lc-sys aws-lc-fips-sys
cargo clippy --manifest-path "$manifest" -- --deny warnings
cargo run --manifest-path "$manifest"

echo "== aws-lc-rs consumers"
manifest=tests/consumer/aws-lc-rs/Cargo.toml
cargo generate-lockfile --manifest-path "$manifest"
cargo fmt --check --manifest-path "$manifest"
metadata=$(cargo metadata --format-version 1 --manifest-path "$manifest")
expect_packages "aws-lc-rs null" "$metadata" aws-lc-rs aws-lc-sys aws-lc-fips-sys
# Metadata still lists ring: rustls-webpki names it in a weak feature and
# quinn-proto needs it on wasm32. Neither may build it for this host.
tree=$(cargo tree --manifest-path "$manifest" --edges normal,build --prefix none --format '{p}')
if grep '^ring v' <<<"$tree" >&2; then
	fail "the aws-lc-rs consumers build ring"
fi
cargo clippy --manifest-path "$manifest" -- --deny warnings
cargo run --manifest-path "$manifest"

echo "== Examples"
# Their manifests patch in the git URLs users copy. A [patch] given by --config
# replaces the manifest's for the same crate.
patch=(
	--config "patch.crates-io.ring.path=\"$PWD/ring\""
	--config "patch.crates-io.aws-lc-rs.path=\"$PWD/aws-lc-rs\""
)
for example in examples/*/; do
	(
		# Cargo finds an example's .cargo/config.toml from the working directory.
		cd "$example"
		cargo generate-lockfile "${patch[@]}"
		cargo fmt --all --check
		metadata=$(cargo metadata "${patch[@]}" --format-version 1)
		expect_packages $'aws-lc-rs null\nring null' "$metadata" ring aws-lc-rs aws-lc-sys aws-lc-fips-sys
		cargo clippy "${patch[@]}" --workspace -- --deny warnings
	)
done
(cd examples/binary-workspace && cargo run "${patch[@]}")
