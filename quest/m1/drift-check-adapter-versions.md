# [XS] Compare full adapter versions in sh/drift.sh

## Goal

`sh/drift.sh` compares full `major.minor.patch` semver tuples when checking whether crates.io has a newer `rind-ring` or `rind-aws-lc-rs` release than each shim's pin, so `just drift` and `.github/workflows/drift.yml` alert on new `rind-ring 0.17.x` and `rind-aws-lc-rs 1.x.y` releases.

Non-goals: bumping `ring/Cargo.toml` to `rind-ring = "0.17.6"` before `0.17.6` is published on crates.io (live crates.io still serves `0.17.5` on `rind 0.5.0`; `0.17.6` exists only unreleased on `kixel-ai/rind` `main`), or changing the `TRACKED_AWS_LC_RS_MINOR` check for upstream `aws-lc-rs`.

## Plan

Decided 2026-12-26 (`quest-import`, Maintainer):
- ✅ Compare full semver tuples (`(.vers | numbers) > ($pin | numbers)`) in `sh/drift.sh`'s `unreviewed` check for both `rind-ring` and `rind-aws-lc-rs`, without bumping `ring/Cargo.toml` until `rind-ring 0.17.6` publishes on crates.io (rejected: comparing full semver only for `0.x` crates while keeping `minor > minor` for `1.x`, which misses `rind-aws-lc-rs` patch releases that carry `rind` upgrades or required APIs such as `1.0.3` and `1.0.4`; closing `#18` and leaving `rind-ring`'s drift check dead).

Root cause (`sh/drift.sh:61-67`, introduced in [PR #13](https://github.com/kixel-ai/rind-patch/pull/13)): `unreviewed($name; $adapter)` captures only `major.minor` from `$dep.req` and filters `select((.vers | minor) > ($pin | minor))`. Because upstream `kixel-ai/rind`'s `sh/adapter-versions.sh` locks `rind-ring` to `0.17.x` (the breaking prefix of `ring 0.17`), `[0, 17] > [0, 17]` is permanently `false` for every `rind-ring` release (`0.17.4` added `wasm32_unknown_unknown_js`, `0.17.5` moved to `rind 0.5.0`, and upcoming `0.17.6` moves to `rind 0.6.0`). Likewise, `rind-aws-lc-rs` shipped `rind 0.4` in `1.0.3` and `rind 0.5` plus `tls_prf` in `1.0.4`.

Implementation steps:
1. Update `unreviewed($name; $adapter)` in `sh/drift.sh:61-67` to capture the full `major.minor.patch` pin from `$dep.req` (e.g., `capture("^[\\^~=]?(?<vers>[0-9]+\\.[0-9]+\\.[0-9]+)$").vers`) and compare `select((.vers | numbers) > ($pin | numbers))`. Update its error message (`cannot read the version of ...`) and the top-of-file comment (`sh/drift.sh:2-3`) so it reflects full version checks for adapters while keeping minor-version tracking for upstream `aws-lc-rs`.
2. Verify with `just drift` against live crates.io (reporting only `aws-lc-rs 1.20.0` while `rind-ring 0.17.5` and `rind-aws-lc-rs 1.0.4` remain latest, and passing with `TRACKED_AWS_LC_RS_MINOR=1.20`), plus injected sparse-index entries via a stand-in `curl` confirming that `rind-ring 0.17.6` and `rind-aws-lc-rs 1.0.5` each fail `sh/drift.sh` while pinned `0.17.5` and `1.0.4` pass.
3. Run `shellcheck sh/drift.sh` (when available) and `just ci`. Record [PR #13](https://github.com/kixel-ai/rind-patch/pull/13) via `quest pr caused-by`.

## Closes

- [kixel-ai/rind-patch#18](https://github.com/kixel-ai/rind-patch/issues/18)
