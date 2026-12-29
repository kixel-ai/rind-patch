# [S] Add scheduled real-world ecosystem swap matrix workflow

## Goal

Continuously prove `VISION.md`'s first-try swap promise across real transitive downstream crates (`sqlx`, `libp2p`, `hickory-dns`, `s2n-quic-crypto`, `rustls-acme`, `boringtun`) without adding any `Cargo.toml` files or clone bloat to `rind-patch`:

- Add `sh/ecosystem.sh` (and a `just ecosystem` recipe) that generates a disposable temporary Cargo workspace in `mktemp -d` patched onto local `$PWD/ring` and `$PWD/aws-lc-rs`, runs `cargo metadata` and `cargo check` for each target crate's pure-Rust TLS/crypto feature set, and asserts zero crates.io `ring`, `aws-lc-rs`, `aws-lc-sys`, or `aws-lc-fips-sys` plus a single resolved `rind` series.
- Add `.github/workflows/ecosystem.yml` running daily (and on `workflow_dispatch`) on `ubuntu-24.04`, wired into `.github/workflows/alert.yml`'s `workflow_run.workflows` list (`[Build, Drift, Ecosystem]`).
- Any real upstream adapter API gap discovered when onboarding a crate is filed as a tracked issue on `kixel-ai/rind` rather than loosening zero-C assertions.

Non-goals: running the ecosystem matrix inside `just ci` or the pre-merge queue (external crates.io churn must never block merges here), adding heavy fixture manifests inside the tracked git tree, or testing C database drivers / native non-crypto system libraries.

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Own a scheduled, non-push-blocking `.github/workflows/ecosystem.yml` + `sh/ecosystem.sh` here using a disposable `mktemp -d` Cargo workspace outside the tracked git tree after `kixel-ai/rind#3032` declined an upstream ecosystem matrix (rejected: narrowing `VISION.md` to drop `sqlx`/`libp2p`/`hickory-dns`; re-filing on `kixel-ai/rind`).

Recurring work & lifecycle:
- **Where it runs:** `.github/workflows/ecosystem.yml` on `main` (daily scheduled cron, offset from `drift.yml`, plus `workflow_dispatch`; `ubuntu-24.04`, `timeout-minutes: 30`).
- **What gates/alerts it:** Non-blocking for PRs and merges; failures on `main` page via `.github/workflows/alert.yml`.
- **When it ends:** Runs until `rind-patch` is archived once transitive `ring`/`aws-lc-rs` adoption is obsolete (`VISION.md`).

Implementation steps:
1. Create `sh/ecosystem.sh` (executable, `set -euo pipefail`, passing `shellcheck`):
   - Share `CARGO_TARGET_DIR` (default `$PWD/target/ecosystem` or caller-provided) and create a temporary directory via `mktemp -d` cleaned up on `EXIT` trap so zero Cargo manifests or lockfiles enter the repository tree.
   - Check each crate in its own small generated crate (so one crate's optional dep cannot mask another's resolution) patching both `ring = { path = "$PWD/ring" }` and `aws-lc-rs = { path = "$PWD/aws-lc-rs" }`:
     - `sqlx` (`default-features = false`, pure-Rust `runtime-tokio` + `tls-rustls-ring` and `tls-rustls-aws-lc-rs`, `postgres`)
     - `libp2p` (`default-features = false`, `noise`, `tls`, `quic`, `tokio`)
     - `hickory-dns` / `hickory-proto` (`default-features = false`, `tls-aws-lc-rs` and `tls-ring`)
     - `s2n-quic-crypto` (default features)
     - `rustls-acme` (default features / `ring` + `aws-lc-rs`)
     - `boringtun` (pure-Rust WireGuard over `ring`)
   - For each entry: run `cargo metadata --format-version 1`, assert every resolved `ring` / `aws-lc-rs` has `source == null` (local shim), zero `aws-lc-sys` / `aws-lc-fips-sys` packages exist on any target, and `[.packages[] | select(.name == "rind")] | length <= 1`; then run `cargo check`.
   - If a crate fails compilation on the currently published `rind-ring`/`rind-aws-lc-rs` due to a verified upstream API gap (or a crate pins an upper-bounded `ring`/`aws-lc-rs` version): file a concrete issue on `kixel-ai/rind` (for API gaps), document the exact crate + upstream issue URL in a `KNOWN_GAPS` comment/skip entry so all passing crates run green immediately, and never weaken the zero-C check.
2. Add an `ecosystem` recipe to `justfile` invoking `sh/ecosystem.sh` (explicitly noting it is excluded from `just ci`).
3. Add `.github/workflows/ecosystem.yml`:
   - `name: Ecosystem`, `permissions: contents: read`, `on: schedule: [{cron: "43 6 * * *"}]` + `workflow_dispatch:`.
   - `concurrency: group: ecosystem-${{ github.ref }}, cancel-in-progress: true`.
   - `runs-on: ubuntu-24.04`, `timeout-minutes: 30`, pinned `actions/checkout` and `dtolnay/rust-toolchain` (matching `build.yml`), running `sh/ecosystem.sh`.
4. Add `Ecosystem` to `.github/workflows/alert.yml`'s `on.workflow_run.workflows` list (`[Build, Drift, Ecosystem]`).
5. Validation:
   - Run `shellcheck sh/ecosystem.sh` and `actionlint .github/workflows/ecosystem.yml .github/workflows/alert.yml`.
   - Run `just ecosystem` (gated via `quest gate`) and confirm all passing crates resolve exclusively to the local shims with zero C crypto crates and leave `git status` clean.
   - Run `just ci` to confirm nothing in the root workspace or examples regressed.

## Related

- [Add mechanical shim, workspace, feature-forwarding, and target gates to sh/check.sh](/quest/m0/mechanical-shim-and-target-gates.md) - keeps fast local/queue checks covering core consumers and shim invariants
- [Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - upstream 1.20 parity bump that may clear any `aws-lc-rs 1.20`-dependent ecosystem gaps
