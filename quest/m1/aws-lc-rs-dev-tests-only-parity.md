# [XS] Remove aws-lc-rs/build.rs dev-tests-only guard to match rind-aws-lc-rs

## Goal

Delete `aws-lc-rs/build.rs` and its `dev-tests-only` refusal in `sh/check.sh` so the `aws-lc-rs` shim stays a pure re-export of `rind-aws-lc-rs` matching `VISION.md` ("thin glass, zero logic") and [kixel-ai/rind#2985](https://github.com/kixel-ai/rind/pull/2985), while continuing to forward `dev-tests-only = ["rind-aws-lc-rs/dev-tests-only"]` and closing [kixel-ai/rind-patch#17](https://github.com/kixel-ai/rind-patch/issues/17).

Non-goals: adding a `build.rs` or `AWS_LC_RS_DEV_TESTS_ONLY` guard in `rind-patch` or `kixel-ai/rind`, or bumping the `rind-aws-lc-rs` pin (still `1.0.4` on crates.io; `aws-lc-rs 1.20.0` API parity is tracked in [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md)).

## Plan

Decided 2026-12-26 (`quest-import`, Maintainer):
- ✅ Initially waited on upstream `kixel-ai/rind` (`quest/m0/aws-lc-rs-dev-tests-only-guard.md`, proposed in [kixel-ai/rind#2969](https://github.com/kixel-ai/rind/pull/2969)) before changing `aws-lc-rs/build.rs` here.

Decided 2026-12-28 (maintainer, /quest-run):
- ✅ Delete `aws-lc-rs/build.rs` and its `dev-tests-only` refusal in `sh/check.sh` to match [kixel-ai/rind#2985](https://github.com/kixel-ai/rind/pull/2985) and `VISION.md` ("thin glass, zero logic"), keeping `dev-tests-only = ["rind-aws-lc-rs/dev-tests-only"]` forwarded in `aws-lc-rs/Cargo.toml` and closing [kixel-ai/rind-patch#17](https://github.com/kixel-ai/rind-patch/issues/17). Premise update: `#2969` was a plan-only PR, and `#2985` permanently dropped `quest/m0/aws-lc-rs-dev-tests-only-guard.md`, deciding `rind-aws-lc-rs` stays build-script-free with no guard because it omits unsafe test RNGs (`rand::unsealed`, `generate_for_test`) and `dev-tests-only` only gates `SecureRandom::mut_fill` delegating to `SystemRandom::fill_impl` (rejected: tightening `aws-lc-rs/build.rs` to reject `AWS_LC_RS_DEV_TESTS_ONLY=0` and documenting env-var overrides as unsupported; dropping this quest and leaving `aws-lc-rs/build.rs` unchanged).

Root cause ([PR #12](https://github.com/kixel-ai/rind-patch/pull/12), commits `0494388` and `9451ce8`): `aws-lc-rs/build.rs:8-16` added a shim-side `AWS_LC_RS_DEV_TESTS_ONLY` guard whose `=0` override lifted the release panic while `rind-aws-lc-rs` still exposed `SecureRandom::mut_fill`, and whose `=1` override did not expose `mut_fill`. Because upstream `rind-aws-lc-rs` deliberately stays build-script-free without unsafe test RNGs, deleting `aws-lc-rs/build.rs` removes the asymmetry and keeps the shim build-script-free.

Implementation steps:
1. Delete `aws-lc-rs/build.rs`.
2. In `sh/check.sh`:
   - Remove the `unset AWS_LC_RS_DEV_TESTS_ONLY` comment/line and the `refuses "dev-tests-only feature only allowed for dev profile builds" check -p aws-lc-rs --release --features dev-tests-only` check.
   - Verify `cargo check -p aws-lc-rs --release --features dev-tests-only` succeeds cleanly (confirming `dev-tests-only = ["rind-aws-lc-rs/dev-tests-only"]` remains forwarded without a release-profile panic).
3. In `VISION.md:9`, replace `guards (once upstream ships them)` with `guards (except compile-erroring on \`fips\` below)` so the removed `dev-tests-only` build script is not misread as missing while upstream stays build-script-free.
4. Run `just ci` and confirm zero crates.io `aws-lc-rs` / `aws-lc-sys` resolution. Record [PR #12](https://github.com/kixel-ai/rind-patch/pull/12) via `quest pr caused-by`.

## Closes

- [kixel-ai/rind-patch#17](https://github.com/kixel-ai/rind-patch/issues/17)
