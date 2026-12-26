# [XS] Align aws-lc-rs dev-tests-only guard and env-var override with rind-aws-lc-rs

## Goal

`aws-lc-rs` matches `rind-aws-lc-rs`'s settled `dev-tests-only` / `AWS_LC_RS_DEV_TESTS_ONLY` behavior — deleting `aws-lc-rs/build.rs` and bumping the `rind-aws-lc-rs` minimum pin once upstream `rind-aws-lc-rs` enforces `cfg(dev_tests_only)` itself (or tightening `aws-lc-rs/build.rs` if upstream stays build-script-free) — and `sh/check.sh` verifies both `AWS_LC_RS_DEV_TESTS_ONLY=0` and `=1`.

Non-goals: implementing `cfg(dev_tests_only)` inside `rind-patch` (the shim only re-exports `rind-aws-lc-rs`, which owns `SecureRandom::mut_fill` in `kixel-ai/rind`), or duplicating the `aws-lc-rs 1.20.0` API parity pin bump tracked in [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md).

## Plan

Decided 2026-12-26 (`quest-import`, Maintainer):
- ✅ Wait for upstream `kixel-ai/rind` (`quest/m0/aws-lc-rs-dev-tests-only-guard.md`, proposed in [kixel-ai/rind#2969](https://github.com/kixel-ai/rind/pull/2969)) to publish a `rind-aws-lc-rs` release before changing `aws-lc-rs/build.rs` here, then delete `aws-lc-rs/build.rs` and bump the pin (or tighten the guard if upstream stays build-script-free) (rejected: tightening `aws-lc-rs/build.rs` immediately in `m0` and touching it twice, since `rind-patch` cannot fix `AWS_LC_RS_DEV_TESTS_ONLY=1` on its own and `rind-aws-lc-rs`'s `mut_fill` delegates to `SystemRandom`; folding `#17` into [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md), which would couple `dev-tests-only` parity to `1.20.0` API parity if they ship separately; closing `#17` without tracking shim cleanup).

Root cause ([PR #12](https://github.com/kixel-ai/rind-patch/pull/12), commits `0494388` and `9451ce8`): `aws-lc-rs/build.rs:8-16` returns early when `AWS_LC_RS_DEV_TESTS_ONLY=0`, lifting the non-dev profile panic while `aws-lc-rs/Cargo.toml:18` still forwards `dev-tests-only = ["rind-aws-lc-rs/dev-tests-only"]` and `rind-aws-lc-rs/src/rand.rs:14,23` gates `SecureRandom::mut_fill` on `#[cfg(feature = "dev-tests-only")]`. Conversely, `AWS_LC_RS_DEV_TESTS_ONLY=1` without `--features dev-tests-only` passes `aws-lc-rs/build.rs` without exposing `mut_fill`.

Implementation steps (once the `## Waiting` upstream release ships on crates.io):
1. Check which path `kixel-ai/rind` shipped for `dev-tests-only`:
   - **If `rind-aws-lc-rs` shipped a `build.rs` emitting `cfg(dev_tests_only)`** (recommended upstream):
     - Delete `aws-lc-rs/build.rs` (upstream's build script enforces the profile guard and gates `mut_fill` consistently).
     - Bump `rind-aws-lc-rs` in `aws-lc-rs/Cargo.toml` to that crates.io release (or keep the pin if already at or above it).
     - Update `sh/check.sh` to verify that `AWS_LC_RS_DEV_TESTS_ONLY=0 cargo check -p aws-lc-rs --release --features dev-tests-only` succeeds without exposing `SecureRandom::mut_fill` and `AWS_LC_RS_DEV_TESTS_ONLY=1` exposes `mut_fill` in dev builds while failing in `--release`.
   - **If `rind-aws-lc-rs` stayed build-script-free** (e.g., `#[cfg(all(feature = "dev-tests-only", not(debug_assertions)))] compile_error!`):
     - Remove the `AWS_LC_RS_DEV_TESTS_ONLY=0` early-return bypass in `aws-lc-rs/build.rs` when `cfg!(feature = "dev-tests-only")` is set (or delete `aws-lc-rs/build.rs` if upstream's guard is sufficient, noting the `PROFILE` vs `debug_assertions` difference), bump the pin, document that `AWS_LC_RS_DEV_TESTS_ONLY` overrides are unsupported, and update `sh/check.sh` to confirm `AWS_LC_RS_DEV_TESTS_ONLY=0 cargo check -p aws-lc-rs --release --features dev-tests-only` is refused.
2. Run `just ci` and confirm zero crates.io `aws-lc-rs` / `aws-lc-sys` resolution. Record [PR #12](https://github.com/kixel-ai/rind-patch/pull/12) via `quest pr caused-by`.

## Waiting

- kixel-ai/rind: [kixel-ai/rind#2969](https://github.com/kixel-ai/rind/pull/2969) (`quest/m0/aws-lc-rs-dev-tests-only-guard.md`) — wait for `rind-aws-lc-rs` to land its `dev-tests-only` / `AWS_LC_RS_DEV_TESTS_ONLY` guard and publish a crates.io release (check `curl -sfL https://index.crates.io/ri/nd/rind-aws-lc-rs | tail -n 1` and verify the published crate's `build.rs` and `src/rand.rs`).

## Closes

- [kixel-ai/rind-patch#17](https://github.com/kixel-ai/rind-patch/issues/17)

## Related

- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - also bumps the `rind-aws-lc-rs` pin in `aws-lc-rs/Cargo.toml` and may land before, with, or after this quest
