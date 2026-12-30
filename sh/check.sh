#!/usr/bin/env bash
# Check both shims as `just ci` and .github/workflows/build.yml do: lints, feature
# edges, no_std and wasm32 targets, then real consumers patched onto each shim and
# the examples patched onto both.
#
# Needs jq, shellcheck, and the x86_64-unknown-none, aarch64-unknown-none,
# wasm32-unknown-unknown, and wasm32-wasip2 Rust targets.
set -euo pipefail

if [[ -n ${CARGO_TARGET_DIR:-} ]]; then
	[[ $CARGO_TARGET_DIR == /* ]] || CARGO_TARGET_DIR="$PWD/$CARGO_TARGET_DIR"
fi

cd "$(dirname "$0")/.."

# Share compiled dependencies across the root workspace, consumer fixtures, and examples.
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}"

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

echo "== Repo invariants"
shellcheck sh/*.sh
if [[ -f .githooks/pre-push ]]; then
	shellcheck .githooks/pre-push
fi
build_script=$(find ring aws-lc-rs -type f -name build.rs -print -quit)
[[ -z $build_script ]] || fail "shim build script found at $build_script"

# Keep this as one metadata and jq pass. The adapter features are checked
# statically because the all-features and no-default-features checks below
# already exercise Cargo's feature resolution at both extremes.
metadata=$(cargo metadata --no-deps --format-version 1)
jq -e --arg root "$PWD" '
  def package($name): .packages[] | select(.name == $name);
  def shim($name; $adapter; $allow):
    (package($name)) as $p |
    ([ $p.features | keys[] | select(. != "default" and (. as $f | ($allow | index($f)) | not)) ]
      | all(.[]; . as $f | ($p.features[$f] | index("\($adapter)/\($f)"))))
    and ([ $p.dependencies[] | select(.kind == null or .kind == "normal") ]
      | length == 1
      and .[0].name == $adapter
      and .[0].source == "registry+https://github.com/rust-lang/crates.io-index")
    and ($p.publish == [])
    and ([ $p.targets[] | select(.kind | index("custom-build")) ] | length == 0);
  (
    ([ .workspace_members[] | split("#")[0] | split("/")[-1] ] | sort == ["aws-lc-rs", "ring"])
    and ([package("ring"), package("aws-lc-rs")]
      | all(.[]; .manifest_path | startswith($root + "/")))
    and shim("ring"; "rind-ring"; [])
    and shim("aws-lc-rs"; "rind-aws-lc-rs"; ["fips"])
  )' <<<"$metadata" >/dev/null || fail "root shim, workspace, dependency, build.rs, or feature-forwarding invariant failed"

while IFS= read -r manifest; do
	case "$manifest" in
		Cargo.toml|ring/Cargo.toml|aws-lc-rs/Cargo.toml) continue ;;
	esac
	cargo metadata --no-deps --format-version 1 --manifest-path "$manifest" |
		jq -e --arg manifest "$PWD/$manifest" '
			[.packages[] | select(.manifest_path == $manifest)] |
			length == 0 or (.[0].publish == [] and (.[0].name | startswith("rind-patch-")))' >/dev/null 2>/dev/null ||
		fail "$manifest must publish = false and use a rind-patch-* package name"
	cargo metadata --no-deps --format-version 1 --manifest-path "$manifest" |
		jq -e --arg root "$PWD" '.workspace_root != $root' >/dev/null ||
		fail "$manifest must be outside the root workspace"
done < <(git ls-files '*Cargo.toml')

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
cargo check -p aws-lc-rs --release --features dev-tests-only
refuses "does not support FIPS" check -p aws-lc-rs --features fips
refuses "does not support FIPS" check --manifest-path tests/consumer/aws-lc-rs/Cargo.toml --features fips-smoke

echo "== Targets"
# Without an OS, getrandom needs a backend named.
RUSTFLAGS='--cfg getrandom_backend="rdrand"' \
	cargo check --workspace --no-default-features --target x86_64-unknown-none
RUSTFLAGS='--cfg getrandom_backend="rdrand"' \
	cargo check --workspace --target x86_64-unknown-none
RUSTFLAGS='--cfg getrandom_backend="rndr" -C target-feature=+rand' \
	cargo check --workspace --no-default-features --target aarch64-unknown-none
RUSTFLAGS='--cfg getrandom_backend="rndr" -C target-feature=+rand' \
	cargo check --workspace --target aarch64-unknown-none
cargo check -p ring --features wasm32_unknown_unknown_js --target wasm32-unknown-unknown
cargo check --workspace --target wasm32-wasip2

(
	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	cat >"$tmp/Cargo.toml" <<EOF
[package]
name = "rind-patch-aws-lc-rs-wasm"
version = "0.0.0"
edition = "2024"
publish = false

[workspace]

[dependencies]
aws-lc-rs = "1"
getrandom = { version = "0.4", features = ["wasm_js"] }

[patch.crates-io]
aws-lc-rs = { path = "$PWD/aws-lc-rs" }
EOF
	mkdir "$tmp/src"
	printf 'fn main() {}\n' >"$tmp/src/main.rs"
	metadata=$(cargo metadata --format-version 1 --manifest-path "$tmp/Cargo.toml")
	expect_packages "aws-lc-rs null" "$metadata" aws-lc-rs aws-lc-sys aws-lc-fips-sys
	if jq -e '.packages[] | select(.name == "ring")' <<<"$metadata" >/dev/null; then
		fail "the isolated aws-lc-rs WASM check resolved ring"
	fi
	cargo check --manifest-path "$tmp/Cargo.toml" --target wasm32-unknown-unknown
)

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
		jq -e '[.packages[] | select(.name == "rind")] | length == 1' <<<"$metadata" >/dev/null ||
			fail "$example resolved more than one rind package"
		cargo clippy "${patch[@]}" --workspace -- --deny warnings
	)
done
(cd examples/binary-workspace && cargo run "${patch[@]}")
