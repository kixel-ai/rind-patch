# Vision

Move every Rust binary off C/BoringSSL (`ring`, `aws-lc-rs`, `aws-lc-sys`) onto [rind](https://github.com/kixel-ai/rind)'s faster, Lean-verified pure-Rust crypto with two lines in `Cargo.toml`, then win so completely this repo can be archived.

## Bets

- **Two-line Trojan horse.** Renames only reach direct deps; libraries cannot patch for callers. `[patch.crates-io]` is Cargo's only lever to strip C toolchains from transitive trees (`quinn`, `s2n-quic-crypto`, `sqlx`, `libp2p`, `hickory-dns`) without forks. Goal: first-try swaps on native, `no_std`, and `wasm32` (per README target setup), for humans and agents.
- **Endgame: become obsolete.** Keep the shims working while transitive `ring`/`aws-lc-rs` exist, while pushing upstream to `CryptoProvider` hooks and native `rind` and moving our stack to Rattle over `rind` kernels ([snek](https://github.com/kixel-ai/snek)) until `rind-patch` can be archived.
- **Thin glass, zero logic.** Pure re-exports of the supported upstream API, adding nothing. API gaps, behavior fixes, guards (except compile-erroring on `fips` below), and ecosystem matrices belong in `kixel-ai/rind`.
- **Tiny clone, fail loud.** Split from `rind` so Cargo clones KB, not 100s of MB of proofs/vectors; every `main` commit churns downstream `Cargo.lock`s. Outrank compatible specs (`0.17.999`, `1.999.0`) and compile-error on `fips` instead of falling back to C (bounded specs like `=0.17.14` still need `cargo tree`).

## Anti-goals

- **Maintenance mode, no busywork.** Reject script refactors, codegen, doc-scraping CI, offline drift harnesses, and fixture `cargo-deny`. Edit only for upstream features/series (`ring 0.18`, `aws-lc-rs 2.0`), `just drift` pin or MSRV bumps, or verified shim/swap bugs.
- **Only current `ring` and `aws-lc-rs` series.** No `ring 0.16`, C/FFI (`aws-lc-sys`, `openssl`, `boring`, `native-tls`), or RustCrypto shims (`rind` retired them).
- **No CLIs, custom registries, or release tags.** Two TOML lines and `rev = "<commit>"` beat extra tooling; keep `main` quiet outside upstream and adapter updates.
