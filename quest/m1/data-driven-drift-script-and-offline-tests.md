# [S] Make sh/drift.sh data-driven from workspace metadata and test it offline in sh/check.sh

## Goal

`sh/drift.sh` discovers every shimmed crate, its tracked semver breaking series, its `rind-*` adapter crate and version pin, its declared `rust-version`, and its feature table directly from root workspace `cargo metadata` (eliminating the hardcoded `ring`/`aws-lc-rs`/`rind-ring`/`rind-aws-lc-rs` repetition), catches upstream `default`-feature changes, feature-to-feature implication drift, upstream breaking-series releases, and adapter MSRV bumps, and accepts `--index-dir <dir>` so `sh/check.sh` runs a fast offline regression suite against `sh/drift.sh` on every `just ci` and `main` build.

Non-goals: generating `ring/Cargo.toml` / `aws-lc-rs/Cargo.toml` or replacing `TRACKED_AWS_LC_RS_MINOR` from `rind-*`'s `[package.metadata.rind.api]` (tracked in [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22)), adding live network queries to `sh/check.sh`, or bumping `aws-lc-rs` to `1.20` (tracked in [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md)).

## Plan

1. **Drive `sh/drift.sh` from root workspace `cargo metadata`**:
   - Read the root workspace's shims from `cargo metadata --no-deps --format-version 1` instead of hardcoding `ring`, `aws-lc-rs`, `rind-ring`, and `rind-aws-lc-rs` across `fetch`, `--slurpfile`, `latest`, `unmirrored`, `unreviewed`, and summary output.
   - For each workspace shim package:
     - Derive its upstream semver breaking-series prefix from `package.version` (`0.<minor>.` for `0.x` shims such as `0.17.999`, `<major>.` for `>=1.0` shims such as `1.999.0`).
     - Discover its single `rind-*` normal dependency as the adapter crate and keep the full `major.minor.patch` numeric comparison landed in PR #20.
     - Fetch `<shim>` and `<adapter>` in one loop into a combined JSON map passed to a single generic `jq` program.
   - Keep `TRACKED_AWS_LC_RS_MINOR` (default `1.19`) working identically so `.github/workflows/drift.yml` and [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) integrate cleanly without breaking callers.

2. **Close upstream drift blind spots in `sh/drift.sh`**:
   - **`default` and intra-feature implication drift**: Extend `unmirrored` beyond feature-name keys to verify that:
     - Every feature in upstream's `default` (excluding explicitly refused features such as `fips`) is also in the shim's `default`.
     - Every upstream feature-to-feature implication (`f -> g` where `g` is another upstream feature name, ignoring `dep:*` and `crate/feature` dependency activations) is mirrored in the shim's `[features]` entry for `f`.
     - Align `aws-lc-rs/Cargo.toml`'s `non-fips` entry to `non-fips = ["aws-lc-sys", "rind-aws-lc-rs/non-fips"]` so it mirrors upstream `aws-lc-rs` (`non-fips = ["aws-lc-sys"]`) and `rind-aws-lc-rs` (`non-fips = ["aws-lc-sys"]`) without false drift noise.
   - **Upstream breaking-series drift**: Check for any non-yanked stable release of each shimmed crate whose breaking series exceeds the shim's tracked series (such as `ring 0.18.0` or `aws-lc-rs 2.0.0`) and report it as drift.
   - **Adapter MSRV (`rust_version`) drift**: Compare the latest non-yanked stable adapter's `rust_version` field from the crates.io sparse index against the shim's declared `rust_version` from `cargo metadata` — padding both versions to three numeric components (`[major, minor, patch]`, defaulting a missing patch to `0`, so `1.90` and `1.90.0` compare equal) — and flag whenever an adapter requires a newer Rust version than the shim declares.

3. **Add `--index-dir <dir>` offline mode and wire regression tests into `sh/check.sh`**:
   - Support `--index-dir <dir>` in `sh/drift.sh` to read `<dir>/<crate>` JSONL sparse-index files directly instead of fetching from `https://index.crates.io`, failing loud on missing files or invalid arguments.
   - Add `tests/drift.sh` (invoked by `sh/check.sh` with zero network access), unsetting `TRACKED_AWS_LC_RS_MINOR` at startup (setting it explicitly only in the override test case so caller env vars cannot break `just ci`) and generating minimal temporary JSONL sparse-index fixtures in `mktemp -d` rather than committing static mock index files, covering:
     - Clean match (`No drift`, exit 0)
     - Unmirrored feature from `features`, `features2`, and implicit optional dependency (non-`dep:`)
     - `dep:`-hidden optional dependency ignored
     - Upstream `default`-feature drift and intra-feature implication drift
     - Adapter patch, minor, and major releases (including multi-digit patch numbers)
     - Upstream breaking-series release (`ring 0.18.0`, `aws-lc-rs 2.0.0`)
     - Adapter `rust_version` MSRV equality (`1.90` vs `1.90.0` passes) and bump above the shim's declared `rust-version` (fails)
     - Yanked and prerelease versions ignored
     - `TRACKED_AWS_LC_RS_MINOR` mismatch and override

4. **Verify**:
   - Run `just ci` to confirm the offline drift suite passes with zero network calls.
   - Run `just drift` against live crates.io and confirm it reports only the expected `aws-lc-rs 1.20.0` tracked-minor drift (and exits 0 with `TRACKED_AWS_LC_RS_MINOR=1.20`).

## Related

- [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) - generates shim manifests and derives tracked upstream versions from `rind-*` metadata; plugs cleanly into the data-driven `sh/drift.sh` structure
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - updates `TRACKED_AWS_LC_RS_MINOR` from `1.19` to `1.20`
- [Unify sh/check.sh workspace harness and share one CARGO_TARGET_DIR](/quest/m1/unify-check-harness-and-shared-target-dir.md) - also refactors `sh/check.sh`
