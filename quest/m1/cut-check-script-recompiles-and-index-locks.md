# [S] Eliminate duplicate compilations and repeated index locks in sh/check.sh

## Goal

`sh/check.sh` cuts redundant dependency compilations, host proc-macro invalidations, and repeated crates.io index refreshes while preserving every shim lint, target check, package-resolution assertion, and runnable consumer/example verification.

Non-goals: refactoring `sh/check.sh` into a new helper framework or adding offline drift tests (rejected in PR #24 under maintenance mode), parallelizing the five sub-workspaces inside `sh/check.sh` (would multiply RAM/disk or serialize on Cargo's `.cargo-lock` under concurrent agent runs), or changing `aws-lc-rs/build.rs`'s release-profile check (tracked in [aws-lc-rs-dev-tests-only-parity](/quest/m1/aws-lc-rs-dev-tests-only-parity.md)).

## Plan

Measured baseline (`Build` CI run `52417601365`, `Check` step = **106 s**; `t3-a75d0c65/target/debug/deps` = **670 MB**, 824 files):
- **213 `Compiling` + 173 `Checking` = 386 `rustc` invocations** across 130 unique crates.
- Running `cargo clippy` immediately before `cargo run` on the three runnable harnesses (`tests/consumer/ring`, `tests/consumer/aws-lc-rs`, `examples/binary-workspace`) takes **25.59 s** (`10.12 s + 11.89 s + 3.58 s`) for check-only `.rmeta` passes followed by **38.52 s** (`14.15 s + 17.18 s + 7.19 s`) for full `.rlib` codegen (**61% of total check time**) and leaves 6–14 duplicate artifacts per heavy crate (`syn` 14 files / ~70 MB, `rind` 8 files / ~100 MB, `rustls` 9 files / ~60 MB, `quinn-proto` / `hyper-rustls` / `tokio-rustls` / `webpki` / `hyper-util` / `futures-util` 9 files each).
- Setting global `RUSTFLAGS='--cfg getrandom_backend="rdrand"'` on `x86_64-unknown-none` (`sh/check.sh:63`) invalidates host proc-macros/build-scripts across the three target checks (`23.2 s` total).
- Five separate online `cargo generate-lockfile` calls (`sh/check.sh:51, 70, 80, 102`) hit `Updating crates.io index` 5× per run and contend on `~/.cargo/.package-cache` across concurrent agents.

Settled decisions:
- ✅ Replace the separate `cargo clippy` + `cargo run` pair on the three runnable binaries (`tests/consumer/ring`, `tests/consumer/aws-lc-rs`, `examples/binary-workspace`) with `cargo rustc ... -- --deny warnings` followed by executing the built binary in `$CARGO_TARGET_DIR/debug/<bin>`, keeping `cargo clippy -- --deny warnings` on the root workspace shims (`ring`, `aws-lc-rs`) and check-only `examples/wasm-browser` (preserves `-D warnings` and `#[expect(...)]` checking on every harness crate without triggering a separate `--emit=metadata` build pass over 106–189 dependencies or tainting dependency cache keys via `RUSTFLAGS`; rejected: dropping `-D warnings` on harnesses altogether; setting `RUSTFLAGS="-D warnings"`, which invalidates all dependency artifacts and fails on warnings in crates.io dependencies).
- ✅ Keep `sh/check.sh` single-stream rather than backgrounding sub-workspaces in parallel (for multi-agent concurrency on shared hosts, capping per-agent fan-out avoids `K × nproc` `rustc` oversubscription and peak RAM spikes while preserving a single `CARGO_TARGET_DIR` across the five manifests).
- ✅ Refresh the crates.io sparse index once at the top of `sh/check.sh` (`cargo generate-lockfile`), then try `cargo generate-lockfile --offline` first on the four subsequent manifests, falling back to online only if a crate is absent from the local cache (eliminates 4 redundant network fetches and shortens `~/.cargo/.package-cache` lock holds without breaking cold caches).

Implementation steps:
1. In `sh/check.sh:63`, replace `RUSTFLAGS='--cfg getrandom_backend="rdrand"' cargo check ...` with `cargo check --config 'target.x86_64-unknown-none.rustflags=["--cfg", "getrandom_backend=\"rdrand\""]' ...`.
2. Add a minimal inline helper in `sh/check.sh` for the 4 post-root lockfile generations (`cargo generate-lockfile --offline "$@" 2>/dev/null || cargo generate-lockfile "$@"`) after line 51's initial `cargo generate-lockfile`.
3. In `sh/check.sh`:
   - `== ring consumers` (lines 74–75): replace `cargo clippy` + `cargo run` with `cargo rustc --manifest-path "$manifest" -- --deny warnings` and `"$CARGO_TARGET_DIR/debug/ring-consumer"`.
   - `== aws-lc-rs consumers` (lines 89–90): replace `cargo clippy` + `cargo run` with `cargo rustc --manifest-path "$manifest" -- --deny warnings` and `"$CARGO_TARGET_DIR/debug/aws-lc-rs-consumer"`.
   - `== Examples` (lines 100–111): keep `cargo clippy "${patch[@]}" --workspace -- --deny warnings` for `examples/wasm-browser` (a `cdylib` with no `cargo run`), and for `examples/binary-workspace` build once with `cargo rustc "${patch[@]}" -p rind-patch-example-app -- --deny warnings` then run `"$CARGO_TARGET_DIR/debug/rind-patch-example-app"`.
4. Run `just ci` from a clean `CARGO_TARGET_DIR` and compare total `rustc` invocations, wall-clock time, and `du -sh "$CARGO_TARGET_DIR"` against the baseline (`386` invocations, `106 s` CI, `848–866 MB` local). Confirm all consumer/example runtime assertions still execute and zero crates.io `ring` / `aws-lc-rs` / `aws-lc-sys` / `aws-lc-fips-sys` packages resolve.

## Related

- [Skip Rust CI on docs-only changes and clean fresh pre-push target dirs](/quest/m1/skip-ci-on-docs-and-clean-pre-push-target.md) - skips `sh/check.sh` altogether on docs/quest-only changes and cleans up fresh worktree `target/` dirs after `pre-push`
- [Align aws-lc-rs dev-tests-only guard and env-var override with rind-aws-lc-rs](/quest/m1/aws-lc-rs-dev-tests-only-parity.md) - removes the `--release` build-script guard check once upstream `rind-aws-lc-rs` ships its own guard
