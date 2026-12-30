#!/usr/bin/env bash
# Check crates.io for upstream features or default-feature changes, breaking
# upstream series, unknown aws-lc-rs minors, newer adapter releases (including
# patches), yanked pins, stale shim features, or adapter MSRV bumps.
# Upstream can fail it with no change here, so .github/workflows/drift.yml
# runs it daily, outside `just ci`.
set -euo pipefail

# The newest aws-lc-rs minor that rind-aws-lc-rs covers. The shim's version,
# 1.999.0, outranks every 1.x release, so Cargo never reports falling behind.
# Set it in the environment to try another value.
TRACKED_AWS_LC_RS_MINOR=${TRACKED_AWS_LC_RS_MINOR:-1.19}
# Upstream aws-lc-rs minor already tracked as an open parity issue in
# kixel-ai/rind (kixel-ai/rind#2870 / quest/m1/bump-rind-aws-lc-rs-1-20.md).
# Reported as a notice in daily CI; newer minors still fail.
# Set to "" to fail on every untracked minor.
KNOWN_AWS_LC_RS_MINOR=${KNOWN_AWS_LC_RS_MINOR-1.20}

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
	--arg known "$KNOWN_AWS_LC_RS_MINOR" \
	--slurpfile ring "$tmp/ring" \
	--slurpfile aws "$tmp/aws-lc-rs" \
	--slurpfile rind_ring "$tmp/rind-ring" \
	--slurpfile rind_aws "$tmp/rind-aws-lc-rs" \
	--slurpfile metadata "$tmp/metadata" '
	def numbers: split(".") | map(tonumber);
	def minor: numbers[:2];
	def msrv: numbers | [.[0], (.[1] // 0), (.[2] // 0)];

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

	def default_features:
		((.features // {}) + (.features2 // {}))["default"] // [] | sort;

	def shim($name):
		$metadata[0].packages | map(select(.name == $name)) | first
		// error("the workspace has no \($name) shim");

	def unmirrored($name):
		(features - (shim($name).features | keys))[] as $feature
		| "\($name) \(.vers) has a feature `\($feature)` that \($name)/Cargo.toml lacks: add it to [features], forwarding it if the adapter supports it";

	def stale_features($name):
		((shim($name).features | keys) - features)[] as $feature
		| "\($name)/Cargo.toml declares feature `\($feature)` that \($name) \(.vers) no longer declares";

	def default_drift($name):
		default_features as $up
		| ((shim($name).features["default"] // []) | sort) as $ours
		| select($up != $ours)
		| "\($name) \(.vers) has default features [\($up | join(", "))], but \($name)/Cargo.toml has [\($ours | join(", "))]";

	def pin_version($name; $adapter):
		(shim($name).dependencies | map(select(.name == $adapter)) | first
			// error("the \($name) shim does not depend on \($adapter)"))
		| .req
		| capture("^[\\^~=]?(?<vers>[0-9]+\\.[0-9]+\\.[0-9]+)$").vers
			// error("cannot read the version of \($adapter) \(.)");

	def unreviewed($name; $adapter):
		pin_version($name; $adapter) as $pin
		| select((.vers | numbers) > ($pin | numbers))
		| "\($adapter) \(.vers) is out, but \($name)/Cargo.toml pins \($pin): review the release and bump the pin";

	def yanked_pin($name; $adapter):
		pin_version($name; $adapter) as $pin
		| select(any(.[]; .vers == $pin and .yanked))
		| "\($adapter) \($pin) pinned by \($name)/Cargo.toml is yanked on crates.io";

	def msrv_drift($name; $adapter):
		select((.rust_version // "") != "")
		| shim($name).rust_version as $ours
		| select(($ours == null) or ((.rust_version | msrv) > ($ours | msrv)))
		| "\($adapter) \(.vers) requires Rust \(.rust_version), above \($name)/Cargo.toml rust-version \($ours // "unset"): bump rust-version in Cargo.toml";

	($tracked | minor) as $tracked_minor
	| (if $known == "" then $tracked_minor else ([$tracked_minor, ($known | minor)] | max) end) as $alert_minor
	| ($ring | latest("ring"; "0.17.")) as $ring_cur
	| ($ring | latest("ring"; "")) as $ring_any
	| ($aws | latest("aws-lc-rs"; "1.")) as $aws_cur
	| ($aws | latest("aws-lc-rs"; "")) as $aws_any
	| ($rind_ring | latest("rind-ring"; "")) as $rind_ring_latest
	| ($rind_aws | latest("rind-aws-lc-rs"; "")) as $rind_aws_latest
	| [
		($aws_cur | select((.vers | minor) > $tracked_minor and (.vers | minor) <= $alert_minor)
			| "aws-lc-rs \(.vers) is out, while the shim tracks \($tracked) (known upstream parity gap up to \($known))")
	] as $notes
	| [
		($ring_any | select((.vers | minor) > [0, 17])
			| "ring \(.vers) is out (new breaking series beyond 0.17.x): review compatibility and whether rind-patch should track it"),
		($aws_any | select((.vers | numbers[0]) > 1)
			| "aws-lc-rs \(.vers) is out (new breaking series beyond 1.x): review compatibility and whether rind-patch should track it"),
		($ring_cur | unmirrored("ring")),
		($aws_cur | unmirrored("aws-lc-rs")),
		($ring_cur | stale_features("ring")),
		($aws_cur | stale_features("aws-lc-rs")),
		($ring_cur | default_drift("ring")),
		($aws_cur | default_drift("aws-lc-rs")),
		($aws_cur | select((.vers | minor) > $alert_minor)
			| "aws-lc-rs \(.vers) is out, but the shim tracks \($tracked): once rind-aws-lc-rs covers its API, bump the pin and TRACKED_AWS_LC_RS_MINOR in sh/drift.sh (or set KNOWN_AWS_LC_RS_MINOR while tracked upstream)"),
		($rind_ring_latest | unreviewed("ring"; "rind-ring")),
		($rind_aws_latest | unreviewed("aws-lc-rs"; "rind-aws-lc-rs")),
		($rind_ring | yanked_pin("ring"; "rind-ring")),
		($rind_aws | yanked_pin("aws-lc-rs"; "rind-aws-lc-rs")),
		($rind_ring_latest | msrv_drift("ring"; "rind-ring")),
		($rind_aws_latest | msrv_drift("aws-lc-rs"; "rind-aws-lc-rs"))
	] as $drift
	| "Latest: ring \($ring_cur.vers), aws-lc-rs \($aws_cur.vers), rind-ring \($rind_ring_latest.vers), rind-aws-lc-rs \($rind_aws_latest.vers)",
	($notes[] | "note: \(.)"),
	($drift[] | "drift: \(.)"),
	if $drift != [] then ("" | halt_error(1)) elif $notes != [] then "No actionable drift" else "No drift" end
'
