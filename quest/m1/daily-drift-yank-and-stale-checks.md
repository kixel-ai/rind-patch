# [XS] Run drift check daily and detect yanked pins and stale shim features

## Goal

Run `.github/workflows/drift.yml` daily instead of weekly and add two small, non-redundant `jq` checks to `sh/drift.sh`:

- `.github/workflows/drift.yml` runs daily (cutting upstream drift lag from 7 days to 1 day on a ~15 s job).
- `sh/drift.sh` additionally fails when:
  - the exact `rind-ring` or `rind-aws-lc-rs` version pinned in `ring/Cargo.toml` or `aws-lc-rs/Cargo.toml` is marked `yanked == true` on crates.io (currently invisible when no newer unyanked adapter release exists), or
  - a shim declares a feature that the latest upstream `ring 0.17.x` or `aws-lc-rs 1.x` release no longer declares (`(shim($name).features | keys) - features`).

Non-goals: adding `DRIFT_INDEX_DIR` or a synthetic `sh/test-drift.sh` offline JSONL test harness (rejected in [PR #24](https://github.com/kixel-ai/rind-patch/pull/24) and this plan), duplicating `sh/check.sh`'s local feature-forwarding check in `sh/drift.sh`, adding redundant `rind_series_split` alerts alongside `unreviewed`, adding `TRACKED_RING_PATCH`, or bumping adapter pins (tracked in `/quest/m1/bump-rind-aws-lc-rs-1-20.md`).

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Trim the drift quest to daily cron + `yanked_pin` + `stale_features` only, dropping `DRIFT_INDEX_DIR`, `sh/test-drift.sh`, `unforwarded`, `rind_series_split`, and `TRACKED_RING_PATCH` (rejected: keeping the offline synthetic JSONL fixture harness previously dropped in [PR #24](https://github.com/kixel-ai/rind-patch/pull/24) and redundant checks; dropping the quest outright and staying weekly without yanked-pin detection).

Recurring work & lifecycle:
- **Where it runs:** `.github/workflows/drift.yml` on `main` (daily cron `17 14 * * *` + `workflow_dispatch`; `ubuntu-24.04`, `timeout-minutes: 10`).
- **What gates/alerts it:** Non-blocking for PRs and merges; actionable drift failures page via `.github/workflows/alert.yml`.
- **When it ends:** Runs until `rind-patch` is archived once transitive `ring`/`aws-lc-rs` adoption is obsolete (`VISION.md`).

Implementation steps:
1. In `sh/drift.sh`:
   - Extract the pinned-version lookup (`pin_version($name; $adapter)`) shared by `unreviewed` and `yanked_pin`.
   - Keep the full slurped adapter arrays unshadowed (bind `latest(...)` to `$rind_ring_latest` / `$rind_aws_latest` instead of overwriting `$rind_ring` / `$rind_aws`) so `yanked_pin($name; $adapter)` inspects the full crates.io sparse-index array for `any(.[]; .vers == $pin and .yanked)` — `latest(...)` filters `.yanked | not` and would miss a yanked pin.
   - Add `stale_features($name)`: flags `((shim($name).features | keys) - features)[]` against `$ring_cur` and `$aws_cur` (verified empty against live crates.io `ring 0.17.14` and `aws-lc-rs 1.20.0`).
   - Update the "weekly" comments (`sh/drift.sh:5`, `sh/drift.sh:15`) to "daily".
2. Update `.github/workflows/drift.yml` (`cron: "17 14 * * *"` and line 6 comment from "weekly" to "daily").
3. Validation:
   - Run `shellcheck sh/drift.sh` and `actionlint .github/workflows/drift.yml`.
   - Run `just drift` against live crates.io and confirm it reports `note:` for `aws-lc-rs 1.20.0` and exits 0 (`No actionable drift`).
   - Spot-check both new checks cleanly with temporary edits or piped JSON (reverted before commit) to verify a yanked pin and an extra bogus shim feature each print `drift:` and exit 1.

## Related

- [Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - clears `KNOWN_AWS_LC_RS_MINOR` and updates `TRACKED_AWS_LC_RS_MINOR` in `sh/drift.sh`
