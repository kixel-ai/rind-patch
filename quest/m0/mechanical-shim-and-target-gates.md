# [S] Add mechanical shim, workspace, feature-forwarding, and target gates to sh/check.sh

## Goal

Convert the prose invariants in `AGENTS.md` and `VISION.md` into fast mechanical checks in `sh/check.sh` (and `.github/workflows/build.yml`):

- Root `[workspace]` is strictly `["ring", "aws-lc-rs"]`; both shims set `publish = false`, have zero `build.rs` files, and depend only on crates.io `rind-ring` / `rind-aws-lc-rs`.
- Every other tracked `Cargo.toml` lives in an excluded `[workspace]`, sets `publish = false` on package manifests, and uses a `rind-patch-*` crate name (`tests/consumer/ring` and `tests/consumer/aws-lc-rs` renamed to `rind-patch-consumer-ring` and `rind-patch-consumer-aws-lc-rs`).
- Dual-shim examples resolve exactly one `rind` package version (preventing silent dual `rind` builds).
- `ring/Cargo.toml` forwards all 7 currently-unforwarded features that `rind-ring` declares; `sh/check.sh` verifies in a single static `jq` pass over `cargo metadata --no-deps` that every non-`default` feature on both shims (outside an explicit small allowlist, currently only `aws-lc-rs`'s `fips`) forwards to `<adapter>/<feature>` (with existing `--all-features` / `--no-default-features` clippy/check proving compilation at both extremes).
- `sh/check.sh` verifies transitive `rustls/fips` refusal (`does not support FIPS`), isolated `aws-lc-rs`-only `wasm32-unknown-unknown` builds (without `ring`), `no_std` default-features builds on `x86_64-unknown-none` and both `--no-default-features` + default-features builds on `aarch64-unknown-none` (matching `README.md`), and `shellcheck` across `sh/*.sh` and `.githooks/pre-push` (while it exists).

Non-goals: per-feature sequential `cargo check` / `cargo metadata` loops across empty no-op features (44 redundant Cargo invocations replaced by one ~5 ms static `jq` check), changing `sh/drift.sh` (covered by `/quest/m1/daily-drift-yank-and-stale-checks.md`), or deleting `.githooks/pre-push` (covered by `/quest/m0/retire-pre-push-hook.md`).

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Enforce shim, workspace, crate-naming, single-`rind`, feature-forwarding, transitive-`fips`, isolated `aws-lc-rs` WASM, `no_std` (`x86_64-unknown-none` + `aarch64-unknown-none`), and `shellcheck` invariants mechanically in `sh/check.sh`, and forward `ring`'s 7 remaining features to `rind-ring` (rejected: leaving these invariants as prose in `AGENTS.md`/`VISION.md`).

Decided 2026-12-29 (Agent, `/quest-plan` simplification):
- ✅ Replace the 44-command per-feature `cargo check` + `cargo metadata` loop with one ~5 ms static `jq` check over `cargo metadata --no-deps` (`ring` and `aws-lc-rs` declare 15+ empty `[]` no-op features on crates.io `rind-ring 0.17.5` / `rind-aws-lc-rs 1.0.4`, and existing `--all-features` / `--no-default-features` clippy/check already prove Cargo resolves and compiles both extremes) and absorb `x86_64-unknown-none` default-features here so all `sh/check.sh` target work lands in one PR (rejected: running 44 sequential Cargo commands per `just ci` run; splitting `x86_64-unknown-none` and `aarch64-unknown-none` into two conflicting `sh/check.sh` PRs).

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
     - Verify via one `cargo metadata --no-deps --format-version 1` pass that:
       - root workspace packages are strictly `aws-lc-rs` and `ring`, each has `publish == []`, no `build.rs` exists under `ring/` or `aws-lc-rs/`, and each has only one normal dependency (`rind-ring` or `rind-aws-lc-rs`) with a registry source (no git/path dependency);
       - for both `ring` (`rind-ring`) and `aws-lc-rs` (`rind-aws-lc-rs`), every declared feature `$f` except `default` and an explicit commented allowlist (currently only `aws-lc-rs`'s `fips`; extend temporarily if upstream adds a new feature before the adapter ships it, matching `sh/drift.sh`) includes `"\($adapter)/\($f)"` in `.features[$f]`.
     - Scan every tracked `Cargo.toml` outside root, `ring/`, and `aws-lc-rs/` (via `git ls-files '*Cargo.toml'`): verify every `[package]` sets `publish = false` and `name` starting with `rind-patch-`, and every manifest directory resolves outside the root workspace (`cargo metadata --no-deps --manifest-path` `workspace_root != "$PWD"`).
   - Expand `== Feature edges`:
     - Keep `cargo check -p aws-lc-rs --release --features dev-tests-only` as the regression guard for [PR #33](https://github.com/kixel-ai/rind-patch/pull/33) / [#17](https://github.com/kixel-ai/rind-patch/issues/17).
     - Check transitive `fips` refusal: `refuses "does not support FIPS" check --manifest-path tests/consumer/aws-lc-rs/Cargo.toml --features fips-smoke`.
   - Expand `== Targets`:
     - Right after `cargo check --workspace --no-default-features --target x86_64-unknown-none`, add default-features `no_std` coverage:
       ```bash
       RUSTFLAGS='--cfg getrandom_backend="rdrand"' \
       	cargo check --workspace --target x86_64-unknown-none
       ```
       (If a published adapter fails `no_std` default-features on `x86_64-unknown-none` or `aarch64-unknown-none`, file the root cause on `kixel-ai/rind` rather than loosening the check.)
     - Add `aarch64-unknown-none` checks (matching `README.md`):
       ```bash
       RUSTFLAGS='--cfg getrandom_backend="rndr" -C target-feature=+rand' \
       	cargo check --workspace --no-default-features --target aarch64-unknown-none
       RUSTFLAGS='--cfg getrandom_backend="rndr" -C target-feature=+rand' \
       	cargo check --workspace --target aarch64-unknown-none
       ```
     - Add an isolated `aws-lc-rs`-only `wasm32-unknown-unknown` check inside a subshell using a temporary crate under `mktemp -d` (cleaned up on subshell `EXIT` trap) with `aws-lc-rs = "1"`, `getrandom = { version = "0.4", features = ["wasm_js"] }`, and `[patch.crates-io] aws-lc-rs = { path = "$PWD/aws-lc-rs" }` (no `ring` dependency): verify `expect_packages "aws-lc-rs null"` (and no `ring`) and `cargo check --target wasm32-unknown-unknown`.
   - Expand `== Examples`:
     - For every dual-shim example (`examples/binary-workspace`, `examples/wasm-browser`), assert `jq -e '[.packages[] | select(.name == "rind")] | length == 1' <<<"$metadata" >/dev/null` so dual-shim workspaces never silently compile two `rind` series.
4. In `.github/workflows/build.yml`:
   - Add `aarch64-unknown-none` to the `dtolnay/rust-toolchain` `targets:` list.
5. Validation:
   - Run `just ci` and confirm all new checks pass cleanly.
   - Verify with targeted negative spot-checks (reverted before commit) that violating crate naming, adding a dummy `ring/build.rs`, dropping a feature forward, or breaking `fips-smoke` fails `sh/check.sh` loudly.

## Related

- [Fix pre-push on no-op pushes and ignore quest.toml in build.yml](/quest/m0/fix-pre-push-noop-and-quest-toml-skip.md) - interim hook and `paths-ignore` fix (disjoint from `sh/check.sh`)
- [Add kixel.quest merge-queue workflows and minimal flake.nix](/quest/m0/add-merge-queue-workflows-and-flake.md) - mirrors the `aarch64-unknown-none` target and `shellcheck` dependency in `rust-toolchain.toml` / `flake.nix`
- [Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - automatically verified by the new single-`rind`-series gate and `no_std` default-features checks
