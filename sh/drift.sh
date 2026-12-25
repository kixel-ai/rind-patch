#!/usr/bin/env bash
# Compare the shims with the latest releases on crates.io, and fail on an
# upstream feature no shim mirrors or a minor release nobody has reviewed.
# Upstream can fail it with no change here, so it runs weekly from .github/workflows/drift.yml rather
# than in `just ci`.
set -euo pipefail

# The newest aws-lc-rs minor that rind-aws-lc-rs covers. The shim's version,
# 1.999.0, outranks every 1.x release, so Cargo never reports falling behind.
# Set it in the environment to try another value.
TRACKED_AWS_LC_RS_MINOR=${TRACKED_AWS_LC_RS_MINOR:-1.19}

cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# One JSON object per published version: https://doc.rust-lang.org/cargo/reference/registry-index.html
fetch() {
	curl --fail --silent --show-error --location --retry 3 --max-time 60 \
		--output "$tmp/$1" "https://index.crates.io/${1:0:2}/${1:2:2}/$1"
}
fetch ring
fetch aws-lc-rs
fetch rind-ring
fetch rind-aws-lc-rs
cargo metadata --no-deps --format-version 1 >"$tmp/metadata"

# shellcheck disable=SC2016 # jq's variables, not the shell's
jq --null-input --raw-output \
	--arg tracked "$TRACKED_AWS_LC_RS_MINOR" \
	--slurpfile ring "$tmp/ring" \
	--slurpfile aws "$tmp/aws-lc-rs" \
	--slurpfile rind_ring "$tmp/rind-ring" \
	--slurpfile rind_aws "$tmp/rind-aws-lc-rs" \
	--slurpfile metadata "$tmp/metadata" '
	def numbers: split(".") | map(tonumber);
	def minor: numbers[:2];

	# The newest version that is neither yanked nor a prerelease.
	def latest($name; $series):
		map(select(.yanked | not)
			| .vers |= sub("\\+.*"; "")
			| select(.vers | test("^[0-9]+\\.[0-9]+\\.[0-9]+$") and startswith($series)))
		| max_by(.vers | numbers)
		// error("crates.io lists no \($name) \($series)x release");

	# Every feature a dependent can request. An optional dependency that no
	# feature names as `dep:` is one too, such as aws-lc-sys.
	def features:
		((.features // {}) + (.features2 // {})) as $declared
		| ($declared | [.[][] | select(startswith("dep:")) | ltrimstr("dep:")]) as $hidden
		| ($declared | keys) + ([.deps[] | select(.optional) | .name] - $hidden)
		| unique;

	def shim($name):
		$metadata[0].packages | map(select(.name == $name)) | first
		// error("the workspace has no \($name) shim");

	def unmirrored($name; $refused):
		(features - (shim($name).features | keys) - $refused)[] as $feature
		| "\($name) \(.vers) has a feature `\($feature)` that \($name)/Cargo.toml lacks: add it to [features], forwarding it if the adapter supports it";

	def unreviewed($name; $adapter):
		(shim($name).dependencies | map(select(.name == $adapter)) | first
			// error("the \($name) shim does not depend on \($adapter)")) as $dep
		| ($dep.req | capture("^[\\^~=]?(?<minor>[0-9]+\\.[0-9]+)\\.[0-9]+$").minor
			// error("cannot read the minor version of \($adapter) \($dep.req)")) as $pin
		| select((.vers | minor) > ($pin | minor))
		| "\($adapter) \(.vers) is out, but \($name)/Cargo.toml pins \($dep.req): review the release and bump the pin";

	($ring | latest("ring"; "0.17.")) as $ring
	| ($aws | latest("aws-lc-rs"; "1.")) as $aws
	| ($rind_ring | latest("rind-ring"; "")) as $rind_ring
	| ($rind_aws | latest("rind-aws-lc-rs"; "")) as $rind_aws
	| [
		($ring | unmirrored("ring"; [])),
		# The shim refuses fips: rind is not FIPS validated.
		($aws | unmirrored("aws-lc-rs"; ["fips"])),
		($aws | select((.vers | minor) > ($tracked | minor))
			| "aws-lc-rs \(.vers) is out, but the shim tracks \($tracked): once rind-aws-lc-rs covers its API, bump the pin and TRACKED_AWS_LC_RS_MINOR in sh/drift.sh"),
		($rind_ring | unreviewed("ring"; "rind-ring")),
		($rind_aws | unreviewed("aws-lc-rs"; "rind-aws-lc-rs"))
	] as $drift
	| "Latest: ring \($ring.vers), aws-lc-rs \($aws.vers), rind-ring \($rind_ring.vers), rind-aws-lc-rs \($rind_aws.vers)",
	($drift[] | "drift: \(.)"),
	if $drift == [] then "No drift" else ("" | halt_error(1)) end
'
