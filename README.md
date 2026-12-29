# rind-patch

Move a Rust binary's whole dependency tree from [ring](https://crates.io/crates/ring)
and [aws-lc-rs](https://crates.io/crates/aws-lc-rs) to
[rind](https://github.com/kixel-ai/rind) with two `[patch.crates-io]` lines in
its workspace root `Cargo.toml`.

This repository holds unpublished shim crates named `ring` and `aws-lc-rs` that
re-export rind's published adapters, [rind-ring](https://crates.io/crates/rind-ring)
and [rind-aws-lc-rs](https://crates.io/crates/rind-aws-lc-rs).

## Pick a route

| You have | Use |
| --- | --- |
| A binary whose dependencies pull in `ring` or `aws-lc-rs` (`quinn`, `reqwest`, `hyper-rustls`, `rcgen`) | This repository: patch both crates, as below |
| A library, or a binary that picks its own `rustls` provider | A native adapter such as [rind-rustls](https://crates.io/crates/rind-rustls), with `rustls`'s built-in providers disabled |
| One crate that calls `ring` or `aws-lc-rs` directly | A dependency rename: `ring = { package = "rind-ring", version = "0.17" }` or `aws-lc-rs = { package = "rind-aws-lc-rs", version = "1" }` |

Cargo reads `[patch.crates-io]` only in the root `Cargo.toml` of the workspace
being built and ignores it in dependencies, so a library cannot patch for its
users. [rind's migration guides](https://rind.kixel.me/from.md) cover the other
routes.

## Usage

1. Add `[patch.crates-io]` to the **workspace root** `Cargo.toml`. Patch both
   crates even if you expect to use only one:

   ```toml
   [patch.crates-io]
   ring = { git = "https://github.com/kixel-ai/rind-patch" }
   aws-lc-rs = { git = "https://github.com/kixel-ai/rind-patch" }
   ```

   `Cargo.lock` records the resolved commit. To pin it across `cargo update` or
   in repos without a committed lockfile, add the same `rev = "<commit>"` to
   both lines (this repo does not publish git tags).

2. Update the lockfile, naming only the crates already present in `Cargo.lock`
   (Cargo rejects names not in the lockfile):

   ```sh
   cargo update -p ring -p aws-lc-rs
   ```

3. Verify resolution, since Cargo **only warns** when a patch goes unused:

   ```sh
   cargo tree --workspace --target all -e normal,build -i ring
   cargo tree --workspace --target all -e normal,build -i aws-lc-rs
   cargo tree --workspace --target all -e normal,build -i aws-lc-sys
   cargo tree --workspace --target all -e normal,build -i aws-lc-fips-sys
   ```

   | Crate | Expected |
   | --- | --- |
   | `ring` | `ring v0.17.999` from `rind-patch`, or absent |
   | `aws-lc-rs` | `aws-lc-rs v1.999.0` from `rind-patch`, or absent |
   | `aws-lc-sys`, `aws-lc-fips-sys` | absent |

   Absent means `did not match any packages` (exit code 101) or
   `nothing to print`. An `ambiguous` specification error means two versions
   resolved, one of them from crates.io.

`Cargo.lock` may still list `ring` when nothing compiles it: `rustls-webpki`'s
`alloc` feature enables `ring?/alloc`, which Cargo locks even when disabled
(`cargo tree` prints `nothing to print`), and `quinn-proto` depends on `ring`
on browser wasm regardless of the native backend (`--target all` shows it).

## Compatibility

| Shim | Version | Meets | Tracks |
| --- | --- | --- | --- |
| [`ring`](ring/Cargo.toml) | `0.17.999` | every compatible `0.17` requirement | `ring` 0.17.14 |
| [`aws-lc-rs`](aws-lc-rs/Cargo.toml) | `1.999.0` | every compatible `1.x` requirement | `aws-lc-rs` 1.19 |

A crate that requires an API added in `aws-lc-rs` 1.20.0 still resolves to the
shim and fails to compile until [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870)
lands.

These consumers are built and exercised against the shims in `just ci`:

| Consumer | On `ring` | On `aws-lc-rs` |
| --- | --- | --- |
| `rustls` 0.23 (TLS 1.2 `tls12` and 1.3) | `ring` | `aws_lc_rs` |
| `quinn-proto` 0.11 (`quinn` forwards the same features) | `rustls-ring` | `rustls-aws-lc-rs` |
| `hyper-rustls` 0.27 | `ring` | `aws-lc-rs` |
| `rcgen` 0.14 | `ring` | `aws_lc_rs` |
| `reqwest` 0.13 | — (no `ring` feature) | `rustls` |
| `jsonwebtoken` 12 | — (no `ring` feature) | `aws_lc_rs` |

`rind-ring` and `rind-aws-lc-rs` omit a few upstream APIs, so callers using
those fail to compile. Their READMEs list the gaps and behavior differences:
[rind-ring](https://github.com/kixel-ai/rind/blob/main/rind-ring/README.md),
[rind-aws-lc-rs](https://github.com/kixel-ai/rind/blob/main/rind-aws-lc-rs/README.md).

## Requirements

- **Rust 1.90+** (for `rind` and edition 2024). No C compiler, CMake, or NASM.
- **WebAssembly**:
  - `wasm32-wasip2` (WASI): works with no extra features.
  - `wasm32-unknown-unknown` (browser): enable `ring`'s
    `wasm32_unknown_unknown_js` feature, or depend on
    `getrandom = { version = "0.4", features = ["wasm_js"] }` (required when
    patching `aws-lc-rs` without `ring`, since `aws-lc-rs` has no browser-RNG
    feature). `getrandom` 0.4 needs no `getrandom_backend` cfg here, unlike 0.3.
- **`no_std`**: requires a global allocator (even without the `alloc` feature)
  and, on targets `getrandom` 0.4 does not support natively, a backend in
  `RUSTFLAGS`. `ring`'s `less-safe-getrandom-*` features are accepted as no-ops.

  | Target | `RUSTFLAGS` |
  | --- | --- |
  | `x86_64` | `--cfg getrandom_backend="rdrand"` |
  | AArch64 with `FEAT_RNG` | `--cfg getrandom_backend="rndr" -C target-feature=+rand` |
  | Others | `--cfg getrandom_backend="custom"`, with [your own source](https://docs.rs/getrandom/0.4/#custom-backend) |
  | ESP-IDF | none (`getrandom` supports it) |

## Examples

`just ci` checks both examples (along with the consumer fixtures in
[`tests/consumer`](tests/consumer)) against this checkout's shims:

- [`examples/binary-workspace`](examples/binary-workspace): workspace running
  `rustls`, `reqwest`, and `quinn-proto` on both shims.
- [`examples/wasm-browser`](examples/wasm-browser): both shims on
  `wasm32-unknown-unknown`.

## Troubleshooting

- **crates.io's `ring` or `aws-lc-rs` still resolves.** Check that the patch is
  in the workspace root and that you ran `cargo update`. Otherwise a crate pins
  an exact or upper-bounded version such as `=0.17.14` or `<1.20` (`cargo tree -i`
  names the crate to upgrade). `ring` 0.16 and older cannot be patched.
- **`rind-aws-lc-rs does not support FIPS`.** Something enables `fips` (such as
  `rustls`'s `fips` feature). `rind` is not FIPS validated, so the shim refuses
  to compile. Disable `fips`, or keep AWS-LC if you need validation.
- **A crate needs AWS-LC's C library or headers.** Unsupported: the `aws-lc-sys`
  feature is accepted for dependency resolution but links nothing.
- **`cargo-deny` rejects the git source or a license.** Allow this repository
  and the licenses of `rind` and its dependencies in `deny.toml`:

  ```toml
  [sources]
  allow-git = ["https://github.com/kixel-ai/rind-patch"]

  [licenses]
  allow = ["Apache-2.0", "BSD-3-Clause", "ISC", "MIT", "Unicode-3.0"]
  ```

## License

Apache-2.0 OR ISC OR MIT-0, at your option, matching `rind`:
[LICENSE-APACHE](LICENSE-APACHE), [LICENSE-ISC](LICENSE-ISC),
[LICENSE-MIT-0](LICENSE-MIT-0).
