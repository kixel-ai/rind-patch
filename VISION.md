# Vision

Move every Rust binary off C/BoringSSL (`ring`, `aws-lc-rs`, and transitively `aws-lc-sys`) onto [rind](https://github.com/kixel-ai/rind)'s faster, Lean-verified pure-Rust crypto with two lines in `Cargo.toml`—proven end-to-end across real crates and targets—then win so completely this repo can be archived.

## Bets

- **Two-line Trojan horse, proven across the ecosystem.** Renames only reach direct deps; libraries cannot patch for callers. `[patch.crates-io]` is Cargo's only lever to strip C toolchains from transitive trees (`rustls`, `quinn`, `reqwest`, `s2n-quic-crypto`, `sqlx`, `libp2p`, `hickory-dns`) without forks. Goal: verified first-try swaps on native, `no_std`, and `wasm32` (WASI + browser), for humans and agents—backed by scheduled real-crate swap checks, not source surveys.
- **Thin glass shims, heavy verification.** Keep `ring/` and `aws-lc-rs/` pure re-exports with zero `build.rs` or custom logic (except compile-erroring on `fips`). API gaps and behavior fixes belong in `kixel-ai/rind`. Spend compute freely on mechanical gates here: feature-edge and forwarding checks, target execution, daily upstream drift detection, and scheduled ecosystem swap matrices.
- **Fail loud, shrink blast radius.** Stay split from `rind` so Cargo clones KB, not 100s of MB of proofs/vectors. Outrank compatible specs (`0.17.999`, `1.999.0`), refuse `fips` at compile time instead of falling back to C (bounded specs like `=0.17.14` still need `cargo tree`), enforce a single `rind` series across dual-shim workspaces, and gate `main` pre-merge so unpinned consumers and `kixel-ai/rind`'s `sh/patch.sh` never see a broken head.
- **Endgame: become obsolete.** Cover active mainline `ring` and `aws-lc-rs` series `rind` adapts—putting any coexisting breaking series (`ring 0.18`, `aws-lc-rs 2.0`) on a separate branch or repo so the unversioned two-line `main` patch never resolves to two candidates—while pushing upstream crates toward `CryptoProvider` hooks and native `rind`, then archive this repo once transitive `ring`/`aws-lc-rs` vanish.

## Anti-goals

- **No logic or compatibility crutches in the shims.** Never add `build.rs`, feature workarounds, or divergent behavior here; delete temporary workarounds the moment upstream `rind` ships the fix.
- **No legacy or C/FFI shims.** Track active mainline `ring` and `aws-lc-rs` series that `rind` adapts—no `ring 0.16`, C/FFI (`aws-lc-sys`, `openssl`, `boring`, `native-tls`), or retired RustCrypto shims.
- **No installable CLIs or custom registries.** Two TOML lines in `Cargo.toml` (plus `rev = "<commit>"` when pinning) must remain sufficient with zero extra user tooling.
- **No verification theater.** Every check must catch a real swap, resolution, feature, target, or drift failure; prune dead hooks, redundant scripts, and stale fixtures aggressively.
