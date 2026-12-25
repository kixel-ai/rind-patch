# [S] Rewrite README as a 5-minute swap guide with compatibility matrix, examples, and llms.txt

## Goal

Engineers and coding agents landing cold on `kixel-ai/rind-patch` can drop `rind-patch` into any Rust binary workspace on the first try: `README.md` gives a 5-minute swap guide, route picker, accurate consumer compatibility matrix, and pitfall checklist; `examples/` provides minimal CI-checked reference manifests; and a root `llms.txt` indexes the repository for agents.

Non-goals: duplicating `rind`'s full API migration tables (link to `https://rind.kixel.me/llms.txt` and adapter READMEs instead) or modifying `kixel-ai/rind`'s docs.

## Plan

Decided 2026-12-25 (`quest-plan`):
- ✅ Keep `examples/` in excluded standalone workspaces (matching `tests/consumer/`) and check them in `just ci` so examples never drift from the shims (rejected: unchecked prose-only snippets).
- ✅ Add a compact llmstxt.org-formatted repo-root `llms.txt` pointing at `README.md`, `ring/Cargo.toml`, `aws-lc-rs/Cargo.toml`, `examples/`, and `https://rind.kixel.me/llms.txt` (rejected: relying solely on `rind`'s site `llms.txt`, which agents inspecting `rind-patch` on GitHub do not see first).

Implementation steps:

1. **Rewrite `README.md`**:
   - **30-second route picker**: when to use `rind-patch` (binaries with transitive hard-wired deps like `quinn`, `reqwest`, `hyper-rustls`, `rcgen`) vs `rind-rustls` / `rind-*` native adapters (libraries, providerless TLS) vs `package = "rind-*"` single-crate rename; explain Cargo's workspace-root-only `[patch.crates-io]` rule and why libraries cannot patch for their users.
   - **5-minute copy-paste swap & verification**: `https://github.com/kixel-ai/rind-patch` (with `rev = "..."` pinning advice for reproducible CI), `cargo update -p ring -p aws-lc-rs`, and exact verification commands (`cargo tree --target all -e normal,build -i ring`, `-i aws-lc-rs`, `-i aws-lc-sys`, `-i aws-lc-fips-sys`), explicitly noting why `Cargo.lock` may still mention `ring` via `rustls-webpki`'s weak optional feature `ring?/alloc` even when uncompiled.
   - **Compatibility matrix**: list tracked upstream versions (`ring 0.17.14`; `aws-lc-rs 1.19` with `1.20.0` tracked in [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870)) and verified consumers (`rustls 0.23` on both `aws_lc_rs` and `ring` including `tls12` — removing the outdated `tls_prf` disclaimer; `quinn 0.11`; `reqwest 0.13`, noting it dropped `rustls-ring`; `jsonwebtoken 12`; `hyper-rustls 0.27`; `rcgen 0.14`).
   - **Prerequisites & troubleshooting**: MSRV `1.90` / Edition 2024; `no_std` targets require both a global allocator (`alloc`) and a `getrandom 0.4` backend (`RUSTFLAGS='--cfg getrandom_backend="rdrand"'` on x86_64, `"rndr"` on AArch64, or `"custom"` with a custom hook — replacing `ring`'s `less-safe-getrandom-custom-or-rdrand` feature; note that `getrandom 0.4` supports `target_os = "espidf"` natively via `esp_fill_random`, so ESP-IDF needs no `getrandom_backend` override); `wasm32-unknown-unknown` requires `RUSTFLAGS='--cfg getrandom_backend="wasm_js"'` (plus `getrandom = { version = "0.4", features = ["wasm_js"] }` when patching `aws-lc-rs` without `ring/wasm32_unknown_unknown_js`); `fips` behavior (compile error once [PR #9](https://github.com/kixel-ai/rind-patch/pull/9) lands, otherwise Cargo silent fallback to `aws-lc-fips-sys`); `cargo-deny` config (`allow-git = ["https://github.com/kixel-ai/rind-patch"]` and `rind`'s `Apache-2.0`, `ISC`, `BSD-3-Clause`, `MIT` licenses); exact-pin / `ring 0.16` bypasses.
2. **Add minimal `examples/`**:
   - `examples/binary-workspace/`: minimal workspace patching `ring` and `aws-lc-rs` with `rustls 0.23` / `reqwest 0.13` / `quinn-proto 0.11`.
   - `examples/wasm-browser/`: minimal `wasm32-unknown-unknown` manifest + `.cargo/config.toml` setting `getrandom_backend="wasm_js"`.
   - Wire a lightweight check of `examples/` into `just ci` so manifests stay valid.
3. **Add `llms.txt`**:
   - Concise llmstxt.org index at repo root listing `README.md`, both shim `Cargo.toml`s, `examples/`, exact verification commands, key pitfalls (MSRV, `fips`, `wasm_js`, `cargo-deny`), and `https://rind.kixel.me/llms.txt`.

## Related

- [Fix no_std, MSRV, adapter pins, feature guards, and repo URLs](/quest/m0/shim-correctness.md) - fixes `moq-dev` links and shim metadata documented here
- [Add no_std, wasm32, and downstream consumer matrix checks to CI](/quest/m0/consumer-ci-and-target-checks.md) - validates the consumer matrix and examples in CI
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - updates the `1.20.0` note once upstream ships
