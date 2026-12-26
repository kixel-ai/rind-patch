# [S] Unify sh/check.sh workspace harness and share one CARGO_TARGET_DIR

## Goal

`sh/check.sh` compiles all five workspaces (root shims, `tests/consumer/ring`, `tests/consumer/aws-lc-rs`, `examples/binary-workspace`, and `examples/wasm-browser`) into one shared `CARGO_TARGET_DIR`, collapses its three repeated consumer/example check blocks into a single workspace-check helper with order-independent package assertions and metadata-driven binary execution, and closes the missing `aws-lc-rs` `ring-io` `--no-default-features` and `examples/wasm-browser` `rind-ring` feature-forwarding checks.

Non-goals: merging `tests/consumer/ring` and `tests/consumer/aws-lc-rs` into one workspace (they stay isolated so mutually-exclusive `rcgen`/`quinn-proto` backend `cfg` paths and single-shim lockfiles are genuinely verified), duplicating [kixel-ai/rind-patch#21](https://github.com/kixel-ai/rind-patch/issues/21) (`cargo-deny`) or [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) (generating shim manifests from `rind-*` metadata), or editing `aws-lc-rs/build.rs` (owned by [aws-lc-rs-dev-tests-only-parity](/quest/m1/aws-lc-rs-dev-tests-only-parity.md)).

## Plan

1. **Share one target directory across all checked workspaces**:
   - Export an absolute `CARGO_TARGET_DIR` near the top of `sh/check.sh` (defaulting to `$PWD/target`, and resolving any relative caller-provided `CARGO_TARGET_DIR` against `$PWD` before exporting so `check_workspace`'s `cd` never creates per-workspace `target/` directories; matches upstream `kixel-ai/rind`'s `sh/patch.sh` `--target-dir target`).
   - Every standalone workspace keeps its own lockfile and isolated dependency resolution while reusing compiled shared dependencies (`rind`, `rustls`, `rustls-webpki`, `quinn-proto`, `hyper-rustls`, `rcgen`, `reqwest`, `tokio`, `hyper`, `bytes`, `serde`, `untrusted`, `zeroize`) in a single root `target/` directory that root `cargo clean` can clear.

2. **Make `expect_packages` order-independent**:
   - Sort both the `jq` output (`| sort`) and the expected lines inside `expect_packages` in `sh/check.sh` so package-source checks do not depend on `cargo metadata`'s `.packages[]` array order (matching upstream `kixel-ai/rind`'s `sh/patch.sh`).

3. **Collapse duplicated consumer and example loops into one `check_workspace` helper**:
   - Replace the three hand-copied verification blocks (`== ring consumers`, `== aws-lc-rs consumers`, `== Examples`) with a single `check_workspace` helper that runs inside a subshell `cd`'d to the workspace directory (so `.cargo/config.toml` always takes effect consistently) and executes:
     - `cargo generate-lockfile` (with any `--config` patch overrides)
     - `cargo fmt --all --check`
     - `cargo metadata --format-version 1` + sorted `expect_packages`
     - Optional host-target banned-crate check via `cargo tree --edges normal,build --prefix none --format '{p}'` (used by `tests/consumer/aws-lc-rs` to ensure host builds compile no `ring` while tolerating `rustls-webpki`'s inactive weak `ring?/alloc` and `quinn-proto`'s `wasm32` `ring` dep in metadata)
     - Optional resolved-feature assertion via `cargo metadata`'s `.resolve.nodes` (used by `examples/wasm-browser` to prove `rind-ring` receives `wasm32_unknown_unknown_js` through the `ring` shim rather than relying solely on `examples/wasm-browser`'s direct `getrandom` dependency)
     - `cargo clippy --workspace -- --deny warnings`
     - Automatic `cargo run` for every local workspace member declaring a `bin` target in the already-fetched `cargo metadata`, removing the hardcoded `(cd examples/binary-workspace && cargo run ...)` special case so any future binary example is automatically executed.

4. **Close the missing `ring-io` `--no-default-features` check**:
   - Under `== Feature edges` in `sh/check.sh`, assert from `cargo metadata` that `aws-lc-rs`'s `ring-io` feature implies `alloc` (and activates `rind-aws-lc-rs/alloc` and `rind-aws-lc-rs/ring-io` under `--no-default-features --features ring-io`) so a missing `ring-io -> alloc` edge fails loud even when `rind-aws-lc-rs` does not gate `Vec` usage on `feature = "alloc"`, and run `cargo check -p aws-lc-rs --no-default-features --features ring-io`.

5. **Verify**:
   - Run `just ci` (and `CARGO_TARGET_DIR=target just ci`) on a clean checkout and confirm only the single target directory is created (no `tests/consumer/*/target` or `examples/*/target`), all consumer and example checks pass, reordering expected lines in `expect_packages` still passes while an unexpected package or source fails, and temporarily removing `alloc` from `aws-lc-rs`'s `ring-io` feature or `rind-ring/wasm32_unknown_unknown_js` from `ring`'s feature table causes `sh/check.sh` to fail loud.

## Related

- [Align aws-lc-rs dev-tests-only guard and env-var override with rind-aws-lc-rs](/quest/m1/aws-lc-rs-dev-tests-only-parity.md) - also updates `== Feature edges` in `sh/check.sh` once upstream ships
- [Make sh/drift.sh data-driven from workspace metadata and test it offline in sh/check.sh](/quest/m1/data-driven-drift-script-and-offline-tests.md) - adds offline drift test invocation to `sh/check.sh`
- [Simplify consumer swap verification UX and enforce doc-to-manifest parity](/quest/m1/simplify-swap-verification-ux-and-doc-parity.md) - adds swap-command and doc-parity checks to `sh/check.sh`
- [kixel-ai/rind-patch#21](https://github.com/kixel-ai/rind-patch/issues/21) - separate supply-chain `cargo-deny` check scope
- [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) - separate shim manifest generation from `rind-*` adapter metadata
