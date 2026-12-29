# [XS] Upgrade drift oracle to daily with ring patch, yank, dual-rind, and offline fixture checks

## Goal

Close the remaining blind spots in `sh/drift.sh`, run `.github/workflows/drift.yml` daily instead of weekly, and guard `sh/drift.sh` against logic regressions with a fast offline fixture test run in `sh/check.sh`:

- `.github/workflows/drift.yml` runs daily (cutting detection lag from 7 days to 1 day on a ~15s job).
- `sh/drift.sh` additionally detects:
  - `ring 0.17.x` patch releases newer than `TRACKED_RING_PATCH=0.17.14` (matching `README.md`),
  - extra/stale features present in a shim manifest that upstream no longer declares (`shim - upstream`),
  - features declared by the pinned `rind-ring` / `rind-aws-lc-rs` adapter that the shim fails to forward (excluding `fips`),
  - yanked pinned adapter versions on crates.io,
  - mismatched `rind` major/minor dependency series between the latest `rind-ring` and `rind-aws-lc-rs` releases.
- `sh/test-drift.sh` runs offline in <100 ms from `sh/check.sh` using synthetic sparse-index JSONL fixtures to verify every pass, note, and failure branch of `sh/drift.sh` (preventing repeat regressions like #18 and PR #29).

Non-goals: adding network calls to `sh/check.sh` or bumping `rind-ring`/`rind-aws-lc-rs` pins (tracked in `/quest/m1/bump-rind-aws-lc-rs-1-20.md`).

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Upgrade `.github/workflows/drift.yml` to daily, add `ring` patch / stale-feature / unforwarded-adapter-feature / yanked-pin / dual-`rind` checks to `sh/drift.sh`, and run fast offline fixture tests (`sh/test-drift.sh`) in `sh/check.sh` (rejected: keeping a 7-day weekly lag on a 15s check and leaving `sh/drift.sh` untested after two logic bugs in 4 days).

Recurring work & lifecycle:
- **Where it runs:** `.github/workflows/drift.yml` on `main` (daily cron `17 14 * * *` + `workflow_dispatch`; `ubuntu-24.04`, `timeout-minutes: 10`).
- **What gates/alerts it:** Non-blocking for PRs and merges; actionable drift failures page via `.github/workflows/alert.yml`.
- **When it ends:** Runs until `rind-patch` is archived once transitive `ring`/`aws-lc-rs` adoption is obsolete (`VISION.md`).

Implementation steps:
1. In `sh/drift.sh`:
   - Support an optional `DRIFT_INDEX_DIR` environment override (when set, read `$DRIFT_INDEX_DIR/{ring,aws-lc-rs,rind-ring,rind-aws-lc-rs}` and `$DRIFT_INDEX_DIR/metadata` instead of curling crates.io / invoking `cargo metadata`) so `sh/test-drift.sh` executes the exact production script offline with zero duplicated `jq` code.
   - Add `TRACKED_RING_PATCH=${TRACKED_RING_PATCH:-0.17.14}` (and `KNOWN_RING_PATCH=${KNOWN_RING_PATCH-}`) to detect newer `ring 0.17.x` patch releases cleanly, mirroring `TRACKED_AWS_LC_RS_MINOR` / `KNOWN_AWS_LC_RS_MINOR`.
   - Extend the `jq` filter with:
     - `stale_features($name)`: flags `(shim($name).features | keys) - features` (typo'd or removed upstream features).
     - `unforwarded($name; $adapter)`: flags any non-`default`, non-`fips` feature declared by the pinned adapter that `shim($name).features[$f]` does not forward as `"\($adapter)/\($f)"` (confirming `ring`'s 7 remaining features either get forwarded first via `/quest/m0/mechanical-shim-and-target-gates.md` or are forwarded in the same pass if this quest lands first — check `ring/Cargo.toml` before merging so `just drift` stays green on `main`!).
     - `yanked_pin($name; $adapter)`: flags when the exact version pinned in `shim($name)` is marked `yanked == true` in the adapter's sparse index.
     - `rind_series_split`: compares the `rind` normal dependency requirement (`kind == null` or `"normal"`) of latest `rind-ring` vs latest `rind-aws-lc-rs` and flags when their major/minor series diverge.
   - Update the top comment from weekly to daily.
2. Add `sh/test-drift.sh` (executable, `set -euo pipefail`, passing `shellcheck`):
   - Generates minimal synthetic sparse-index + metadata JSON fixtures under `mktemp -d` (cleaned up on `EXIT`) and invokes `sh/drift.sh` with `DRIFT_INDEX_DIR="$tmp"` and explicit `TRACKED_RING_PATCH`, `KNOWN_RING_PATCH`, `TRACKED_AWS_LC_RS_MINOR`, and `KNOWN_AWS_LC_RS_MINOR` environment overrides in every test case (so live default bumps in `sh/drift.sh`, such as `/quest/m1/bump-rind-aws-lc-rs-1-20.md`, never break offline tests), covering:
     - Clean baseline (`No drift`, exit 0).
     - Known `aws-lc-rs` minor gap (`note:`, `No actionable drift`, exit 0) vs unknown `aws-lc-rs` minor (`drift:`, exit 1) vs `KNOWN_AWS_LC_RS_MINOR=""` (exit 1).
     - `ring 0.17.15` patch bump (`drift:`, exit 1) and `ring 0.18.0` / `aws-lc-rs 2.0.0` breaking series (`drift:`, exit 1).
     - Unmirrored upstream feature, stale shim feature, unforwarded adapter feature, and default-feature drift (each exit 1).
     - Newer adapter release (including 0.x patch bump), adapter MSRV bump, yanked pinned adapter, and mismatched `rind` series between latest adapters (each exit 1).
3. Wire `sh/test-drift.sh` into `sh/check.sh` (under `== Lints` or `== Drift self-test`, taking <100 ms with zero network access).
4. Update `.github/workflows/drift.yml` (`cron: "17 14 * * *"` and comment), `justfile` (comment), and `AGENTS.md` if any "weekly" phrasing remains.
5. Validation:
   - Run `shellcheck sh/drift.sh sh/test-drift.sh sh/check.sh` and `actionlint .github/workflows/drift.yml`.
   - Run `sh/test-drift.sh`, `just drift` (confirming live crates.io reports `note:` for `aws-lc-rs 1.20.0` and exits 0), and `just ci`.

## Related

- [Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - clears `KNOWN_AWS_LC_RS_MINOR` and updates `TRACKED_AWS_LC_RS_MINOR`
- [Add mechanical shim, workspace, feature-forwarding, and target gates to sh/check.sh](/quest/m0/mechanical-shim-and-target-gates.md) - forwards `ring`'s 7 remaining features to `rind-ring`
