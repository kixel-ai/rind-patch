# [S] Add mechanical shim, workspace, feature-forwarding, and target gates to sh/check.sh

## Goal

Convert the prose invariants in `AGENTS.md` and `VISION.md` into mechanical checks in `sh/check.sh` (and `.github/workflows/build.yml`):

- Root `[workspace]` is strictly `["ring", "aws-lc-rs"]`; both shims set `publish = false`, have zero `build.rs` files, and depend only on crates.io `rind-ring` / `rind-aws-lc-rs`.
- Every other tracked `Cargo.toml` lives in an excluded `[workspace]`, sets `publish = false` on package manifests, and uses a `rind-patch-*` crate name (`tests/consumer/ring` and `tests/consumer/aws-lc-rs` renamed to `rind-patch-consumer-ring` and `rind-patch-consumer-aws-lc-rs`).
- Dual-shim examples resolve exactly one `rind` package version (preventing silent dual `rind` builds).
- `ring/Cargo.toml` forwards all 7 currently-unforwarded features that `rind-ring` declares; `sh/check.sh` checks every non-`fips` feature in isolation (`--no-default-features --features <f>`) on both shims and asserts via `cargo metadata` `.resolve.nodes` that every forwarded feature activates on its adapter.
- `sh/check.sh` verifies transitive `rustls/fips` refusal (`does not support FIPS`), isolated `aws-lc-rs`-only `wasm32-unknown-unknown` builds (without `ring`), `aarch64-unknown-none` `no_std` builds (both `--no-default-features` and default features, matching `README.md`), and `shellcheck` across `sh/*.sh` and `.githooks/pre-push` (while it exists).

Non-goals: running the scheduled multi-crate ecosystem matrix here (covered by `/quest/m1/scheduled-ecosystem-swap-matrix.md`), changing `sh/drift.sh` (covered by `/quest/m1/daily-drift-oracle-and-offline-tests.md`), or deleting `.githooks/pre-push` (covered by `/quest/m0/retire-pre-push-hook.md`).

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Enforce all shim, workspace, crate-naming, single-`rind`, feature-edge, transitive-`fips`, isolated `aws-lc-rs` WASM, `aarch64-unknown-none`, and `shellcheck` invariants mechanically in `sh/check.sh`, and forward `ring`'s 7 remaining features to `rind-ring` (rejected: leaving these invariants as prose in `AGENTS.md`/`VISION.md` or deferring them under the retired maintenance-mode freeze).

Implementation steps:
1. Rename consumer fixtures to match the Cargo recursive git-repo scan naming rule:
   - `tests/consumer/ring/Cargo.toml`: `name = "rind-patch-consumer-ring"`.
   - `tests/consumer/aws-lc-rs/Cargo.toml`: `name = "rind-patch-consumer-aws-lc-rs"`, and add `[features] fips-smoke = ["rustls/fips"]` for the transitive `fips` refusal check.
2. In `ring/Cargo.toml`:
   - Forward `dev_urandom_fallback`, `less-safe-getrandom-custom-or-rdrand`, `less-safe-getrandom-espidf`, `slow_tests`, `test_logging`, `unstable-testing-arm-no-hw`, and `unstable-testing-arm-no-neon` to `rind-ring/<feature>` (matching `aws-lc-rs/Cargo.toml` and `rind-ring 0.17.5`, so any future adapter behavior on those features is never silently swallowed; update the `[features]` comment accordingly).
3. In `sh/check.sh`:
   - Update the header comment to list `shellcheck` and `aarch64-unknown-none` alongside `jq`, `x86_64-unknown-none`, `wasm32-unknown-unknown`, and `wasm32-wasip2`.
   - Add a `== Repo invariants` section:
     - Run `shellcheck sh/*.sh` (and `.githooks/pre-push` if `[ -f .githooks/pre-push ]`).
     - Verify via `cargo metadata --no-deps --format-version 1` that root workspace packages are strictly `aws-lc-rs` and `ring`, each has `publish == []`, no `build.rs` exists under `ring/` or `aws-lc-rs/`, and each has only one normal dependency (`rind-ring` or `rind-aws-lc-rs`) with a registry source (no git/path dependency).
     - Scan every tracked `Cargo.toml` outside root, `ring/`, and `aws-lc-rs/` (via `git ls-files '*Cargo.toml'`): verify every `[package]` sets `publish = false` and `name` starting with `rind-patch-`, and every manifest directory resolves outside the root workspace (`cargo metadata --no-deps --manifest-path` `workspace_root != "$PWD"`).
   - Expand `== Feature edges`:
     - For both `ring` and `aws-lc-rs`, iterate every non-`fips` feature (excluding `default`): run `cargo check -p <shim> --no-default-features --features "$f"` and verify via `cargo metadata --format-version 1` `.resolve.nodes` that `<adapter>` activates `"$f"`.
     - Check transitive `fips` refusal: `refuses "does not support FIPS" check --manifest-path tests/consumer/aws-lc-rs/Cargo.toml --features fips-smoke`.
   - Expand `== Targets`:
     - Add `aarch64-unknown-none` checks (matching `README.md`):
       ```bash
       RUSTFLAGS='--cfg getrandom_backend="rndr" -C target-feature=+rand' \
       	cargo check --workspace --no-default-features --target aarch64-unknown-none
       RUSTFLAGS='--cfg getrandom_backend="rndr" -C target-feature=+rand' \
       	cargo check --workspace --target aarch64-unknown-none
       ```
     - Add an isolated `aws-lc-rs`-only `wasm32-unknown-unknown` check using a temporary crate under `mktemp -d` (cleaned up on `EXIT` trap) with `aws-lc-rs = "1"`, `getrandom = { version = "0.4", features = ["wasm_js"] }`, and `[patch.crates-io] aws-lc-rs = { path = "$PWD/aws-lc-rs" }` (no `ring` dependency): verify `expect_packages "aws-lc-rs null"` (and no `ring`) and `cargo check --target wasm32-unknown-unknown`.
   - Expand `== Examples`:
     - For every dual-shim example (`examples/binary-workspace`, `examples/wasm-browser`), assert `jq -e '[.packages[] | select(.name == "rind")] | length == 1' <<<"$metadata" >/dev/null` so dual-shim workspaces never silently compile two `rind` series.
4. In `.github/workflows/build.yml`:
   - Add `aarch64-unknown-none` to the `dtolnay/rust-toolchain` `targets:` list.
5. Validation:
   - Run `just ci` and confirm all new checks pass cleanly.
   - Verify with targeted negative spot-checks (reverted before commit) that violating crate naming, adding a dummy `ring/build.rs`, dropping a feature forward, or breaking `fips-smoke` fails `sh/check.sh` loudly.

## Related

- [Fix pre-push on no-op pushes and check no_std default features](/quest/m0/fix-pre-push-noop-and-nostd-default-check.md) - adds the `x86_64-unknown-none` default-features check in `sh/check.sh`
- [Add kixel.quest merge-queue workflows and minimal flake.nix](/quest/m0/add-merge-queue-workflows-and-flake.md) - mirrors the `aarch64-unknown-none` target and `shellcheck` dependency in `rust-toolchain.toml` / `flake.nix`
- [Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - automatically verified by the new single-`rind`-series gate
