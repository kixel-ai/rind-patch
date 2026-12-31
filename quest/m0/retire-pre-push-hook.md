# [S] Retire .githooks/pre-push and build.yml now that the kixel.quest merge queue is live

## Goal

Land the single final `m0` cleanup PR now that `kixel.quest`'s merge queue (`Queue / Check`) is enforced on `main` (via the [`Quest land` ruleset](https://github.com/kixel-ai/rind-patch/rules/30955258)):

- Delete `.githooks/pre-push` (per its own retirement comment) and `.github/workflows/build.yml`, and trim `.github/workflows/alert.yml` to watch `[Drift]` only—eliminating duplicate CI runs, duplicate path-filter lists, and Nix-vs-rustup toolchain drift between `Queue / Check` and `Build`.
- Fix `.github/workflows/drift.yml` so root `rust-toolchain.toml` no longer causes daily `cargo metadata` runs to auto-download `clippy`, `rustfmt`, and four cross-compilation targets.
- Unify workflow linting (`actionlint`) into `sh/check.sh` and tighten the remaining `sh/check.sh` checks (exercise an `aws_lc_rs` symbol in the isolated WASM check, check all shim dependency kinds plus `uses_default_features == false`, and eliminate redundant `cargo metadata` invocations).
- Update `AGENTS.md` to reflect `Queue / Check` as the sole `main` CI gate and enter quiet maintenance mode.

Non-goals: keeping post-merge x86_64 CI on `main`, reverting `flake.nix` / `queue*.yml`, or adding new verification frameworks beyond tightening `sh/check.sh`.

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Delete `.githooks/pre-push` once the `kixel.quest` merge queue enforces `Queue / Check` on `main`, eliminating duplicated path-filter logic and hook maintenance (rejected: keeping `.githooks/pre-push` alongside an active merge queue).

Decided 2026-12-30 (Maintainer, `/quest-plan`):
- ✅ Delete `.github/workflows/build.yml` now that `Queue / Check` is live and trim `.github/workflows/alert.yml` to `workflows: [Drift]` — `rind-patch` is 17 lines of pure `pub use` re-exports (platform crypto tests live in `kixel-ai/rind`), `sh/check.sh` already cross-checks `x86_64-unknown-none` and `aarch64-unknown-none` on ARM64, and retiring `build.yml` eliminates duplicate `just ci` runs, duplicate `paths-ignore` lists, and day-zero toolchain drift between `flake.lock`'s pinned `rust-overlay` and floating `dtolnay/rust-toolchain` (rejected: keeping `build.yml` switched to `setup-nix`; reverting PR #40's merge queue and `flake.nix`; keeping both `build.yml` and `queue-build.yml` as-is).
- ✅ Fold all 2026-12-30 audit follow-ups (`drift.yml` `RUSTUP_TOOLCHAIN=stable`, moving `actionlint` into `sh/check.sh`, exercising `aws_lc_rs` in the isolated WASM check, and `sh/check.sh` metadata/dep invariant tightening) into this single `m0` cleanup quest so `main` takes one final `m0` PR instead of extra lockfile-churning commits (rejected: shipping a separate immediate PR for `drift.yml` and `sh/check.sh`; dropping the `sh/check.sh` polish).

Implementation steps:
1. Confirm `Queue / Check` is still required on `main`: the [`Quest land` ruleset](https://github.com/kixel-ai/rind-patch/rules/30955258) has enforced it since 2026-12-30.
2. Delete `.githooks/pre-push` and `.github/workflows/build.yml`.
3. Update `.github/workflows/alert.yml`: change `workflows: [Build, Drift]` to `workflows: [Drift]`.
4. Update `.github/workflows/drift.yml`: set `env: RUSTUP_TOOLCHAIN: stable` on the job (or `Compare with crates.io` step) so `rustup` ignores root `rust-toolchain.toml` instead of downloading `clippy`, `rustfmt`, and four cross targets on every daily `cargo metadata` run.
5. Update `sh/check.sh` and `.github/workflows/queue-build.yml`:
   - Remove the `.githooks/pre-push` `shellcheck` branch from `sh/check.sh`, add `actionlint .github/workflows/*.yml` to `== Repo invariants` (updating the header comment to list `actionlint`), and remove the now-redundant `actionlint` line from `.github/workflows/queue-build.yml` so `Queue / Check` runs `just ci` directly for non-docs changes.
   - In `sh/check.sh`'s `jq` shim invariant check, assert all dependencies (not only `normal`—rejecting stray `dev-dependencies` or `build-dependencies`) match the single crates.io adapter and have `uses_default_features == false`.
   - Reuse `$metadata` in `== Lints` instead of re-running `cargo metadata --no-deps`, and combine the two `cargo metadata` invocations per manifest in the `git ls-files '*Cargo.toml'` loop into one pass.
   - In the isolated `aws-lc-rs` `wasm32-unknown-unknown` check, call an `aws_lc_rs` symbol (e.g., `let _ = aws_lc_rs::rand::SystemRandom::new();`) instead of an empty `fn main() {}` so the re-export and `getrandom` path compile end-to-end.
6. Update `AGENTS.md`: state that `Queue / Check` (`.github/workflows/queue.yml` -> `.github/workflows/queue-build.yml` via `kixel.quest`'s merge queue) gates `main` pre-merge, remove the `.github/workflows/build.yml` and `.githooks/pre-push` mentions, and note updating `flake.lock` alongside MSRV bumps if the pinned Nix Rust toolchain falls behind.
7. Validation: run `nix develop --command just ci` (inside `quest gate`) and `quest check`, verify `drift.yml` runs cleanly without triggering `rust-toolchain.toml` downloads (e.g., `RUSTUP_TOOLCHAIN=stable sh/drift.sh`), and confirm `rg -n 'pre-push|build\.yml'` leaves no stale references in active docs, scripts, or workflows.
