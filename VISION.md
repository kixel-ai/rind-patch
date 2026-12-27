# Vision

Move every Rust binary off C/BoringSSL (`ring`, `aws-lc-rs`, `aws-lc-sys`) onto [rind](https://github.com/kixel-ai/rind)'s faster, Lean-verified pure-Rust crypto with two lines in `Cargo.toml`. Then win so completely that this repo gets archived.

## Bets

- **Two-line Trojan horse.** Renames only reach direct deps; libraries cannot patch for callers. `[patch.crates-io]` is Cargo's only lever to strip C toolchains and BoringSSL from transitive trees (`quinn`, `s2n-quic`, `sqlx`, `libp2p`, `hickory-dns`) without forks. Swaps work first try on native, `no_std`, and `wasm32`, for humans and agents.
- **Endgame: delete this repo.** Shims are a bridge, not the destination. Push upstream crates toward pluggable `CryptoProvider` hooks and native `rind` while our own stack moves to Rattle over `rind` kernels ([rattle2](https://github.com/kixel-ai/rattle2)). When transitive `ring`/`aws-lc-rs` vanish, archive `rind-patch`.
- **Thin glass, zero logic.** Pure re-exports of upstream's exact API, adding nothing. API gaps, behavior fixes, guards (`dev-tests-only`), and wide ecosystem matrices live in `kixel-ai/rind`.
- **Tiny clone, fail loud.** Split from `rind` so Cargo clones KB, not hundreds of MB of proofs and vectors; every `main` commit churns downstream `Cargo.lock`s. Outrank upstream (`0.17.999`, `1.999.0`) and compile-error on `fips`: never fall back to C.

## Anti-goals

- **Maintenance mode, no busywork.** Reject script refactors, manifest codegen, doc-scraping CI, offline drift harnesses, and fixture `cargo-deny`. Edit only for upstream feature/series changes (`ring 0.18`, `aws-lc-rs 2.0`), required bugfix floors, MSRV bumps, or broken swap UX.
- **Only `ring 0.17` and `aws-lc-rs 1.x`.** No `ring 0.16`, C/FFI (`aws-lc-sys`, `openssl`, `boring`, `native-tls`), or RustCrypto shims (`rind` retired them).
- **No CLIs, custom registries, or routine pin churn.** Two TOML lines beat any installed tool. Caret floors already pull compatible adapters; bump pins only for a needed fix or API.
