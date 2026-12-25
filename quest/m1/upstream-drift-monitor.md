# [S] Add scheduled upstream feature and version drift check

## Goal

A weekly read-only GitHub Actions workflow (`Drift`, wired into `.github/workflows/alert.yml`) compares the latest crates.io `ring 0.17.x`, `aws-lc-rs 1.x`, `rind-ring`, and `rind-aws-lc-rs` manifests against `rind-patch`, failing loudly whenever upstream adds an unmirrored Cargo feature or publishes a new minor release beyond what the shims track.

Non-goals: auto-opening PRs or committing to `main` from CI (workflow stays `permissions: contents: read` and reports drift via `alert.yml`).

## Plan

Decided 2026-12-25 (`quest-plan`):
- ✅ Query the crates.io sparse index (`https://index.crates.io/...`) in a small read-only script invoked by `.github/workflows/drift.yml` and alert via existing `.github/workflows/alert.yml` (rejected: polling via Cargo build failures alone, which misses new optional features and silent minor-version drift like `aws-lc-rs 1.20.0`).

Implementation steps:

1. **Add drift-check script (e.g., `sh/drift.sh`)**:
   - Fetch the latest non-yanked sparse-index entries for `ring` (`0.17.x`), `aws-lc-rs` (`1.x`), `rind-ring` (`0.17.x`), and `rind-aws-lc-rs` (`1.x`).
   - Compare upstream `ring 0.17.x` features against `ring/Cargo.toml` `[features]` and fail if any upstream feature is missing.
   - Compare upstream `aws-lc-rs 1.x` features against `aws-lc-rs/Cargo.toml` `[features]` (accounting explicitly for `fips` if not yet landed) and fail if any upstream feature is missing.
   - Check latest `aws-lc-rs 1.x` minor version against a checked-in `TRACKED_AWS_LC_RS_MINOR` (initially `"1.19"`, bumped to `"1.20"` by [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md)), failing with an actionable message when upstream ships a newer minor so `1.999.0` cannot silently outrun `rind-aws-lc-rs` unnoticed.
   - Check latest `rind-ring` and `rind-aws-lc-rs` releases against the shims' `[dependencies]` pins and fail if a new minor version is published on crates.io without reviewing the pin.
   - Add a `just drift` recipe (kept outside `just ci` so local pre-push stays fast and offline-friendly).
2. **Add `.github/workflows/drift.yml` and wire into `.github/workflows/alert.yml`**:
   - Trigger weekly (`schedule`) and via `workflow_dispatch`, with `permissions: contents: read`, pinned action SHAs matching `.github/workflows/build.yml`, and `timeout-minutes: 10`.
   - Add `Drift` to `.github/workflows/alert.yml`'s `workflow_run.workflows` list (`[Build, Drift]`) so drift failures trigger `t3-alerts` / Discord.
3. **Verify**: run `just drift` locally and confirm it reports the live `aws-lc-rs 1.20.0` drift cleanly when `TRACKED_AWS_LC_RS_MINOR=1.19` and passes when simulating `1.20`.

## Related

- [Add no_std, wasm32, and downstream consumer matrix checks to CI](/quest/m0/consumer-ci-and-target-checks.md) - complements push-time CI with scheduled upstream drift detection
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - bumps the tracked `aws-lc-rs` minor to `1.20`
