# rind-patch

Move a Rust binary's whole dependency tree from [ring](https://crates.io/crates/ring)
and [aws-lc-rs](https://crates.io/crates/aws-lc-rs) to
[rind](https://github.com/kixel-ai/rind) by adding two lines to its root `Cargo.toml`.

This repository holds a crate named `ring` and one named `aws-lc-rs`, which
re-export rind's adapters, [rind-ring](https://crates.io/crates/rind-ring) and
[rind-aws-lc-rs](https://crates.io/crates/rind-aws-lc-rs). crates.io has both
names, so neither is published.

## Pick a route

| You have | Use |
| --- | --- |
| A binary whose dependencies pull in ring or aws-lc-rs (quinn, reqwest, hyper-rustls, rcgen) | This repository: patch both, as below |
| A library, or a binary that picks its own rustls provider | A native adapter such as [rind-rustls](https://crates.io/crates/rind-rustls), with rustls's own providers off |
| One crate that calls ring or aws-lc-rs itself | A rename there: `ring = { package = "rind-ring", version = "0.17" }` or `aws-lc-rs = { package = "rind-aws-lc-rs", version = "1" }` |

Cargo reads `[patch.crates-io]` only in the root `Cargo.toml` of the workspace
being built and ignores it in dependencies, so a library cannot patch for its
users. [rind's guides](https://rind.kixel.me/from.md) cover the other routes.

## Swap in 5 minutes

1. Add the patch to the **workspace root** `Cargo.toml`. Patch both crates, even
   if you think you use only one:

   ```toml
   [patch.crates-io]
   ring = { git = "https://github.com/kixel-ai/rind-patch" }
   aws-lc-rs = { git = "https://github.com/kixel-ai/rind-patch" }
   ```

   `Cargo.lock` records the commit. To hold it through `cargo update` too, or
   where no lockfile is committed, add the same `rev = "<commit>"` to both lines.

2. Move the lockfile onto the patch. Name only the crates your `Cargo.lock` has,
   since Cargo rejects the others:

   ```sh
   cargo update -p ring -p aws-lc-rs
   ```

3. Check what resolved, since Cargo **only warns** when a patch goes unused:

   ```sh
   cargo tree --target all -e normal,build -i ring
   cargo tree --target all -e normal,build -i aws-lc-rs
   cargo tree --target all -e normal,build -i aws-lc-sys
   cargo tree --target all -e normal,build -i aws-lc-fips-sys
   ```

   | Crate | Expected |
   | --- | --- |
   | `ring` | `ring v0.17.999` from rind-patch, or absent |
   | `aws-lc-rs` | `aws-lc-rs v1.999.0` from rind-patch, or absent |
   | `aws-lc-sys`, `aws-lc-fips-sys` | absent |

   Absent means `did not match any packages` (exit code 101) or `nothing to print`.
   An error that a specification is `ambiguous` means two versions resolved, one
   of them from crates.io.

`Cargo.lock` may list `ring` though nothing compiles it. rustls-webpki's `alloc`
feature names `ring?/alloc`, and Cargo locks such an optional dependency even
while it is off. `cargo tree` then says `nothing to print`. quinn-proto also
uses ring on browser wasm whichever backend you pick, so `--target all` shows it.

## Examples

`just ci` checks each against this checkout's shims:

- [`examples/binary-workspace`](examples/binary-workspace): a workspace running
  rustls, reqwest, and quinn-proto on both shims.
- [`examples/wasm-browser`](examples/wasm-browser): both shims on
  `wasm32-unknown-unknown`.

## Compatibility

| Shim | Version | Meets | Tracks |
| --- | --- | --- | --- |
| [`ring`](ring/Cargo.toml) | 0.17.999 | every compatible 0.17 requirement | ring 0.17.14 |
| [`aws-lc-rs`](aws-lc-rs/Cargo.toml) | 1.999.0 | every compatible 1.x requirement | aws-lc-rs 1.19 |

A crate that needs an API new in aws-lc-rs 1.20.0 still resolves to the shim, then
fails to compile, until [rind#2870](https://github.com/kixel-ai/rind/issues/2870) closes.

These consumers were built and run through the shims:

| Consumer | On `ring` | On `aws-lc-rs` |
| --- | --- | --- |
| rustls 0.23, TLS 1.2 (`tls12`) and 1.3 | `ring` | `aws_lc_rs` |
| quinn 0.11 | `rustls-ring` | `rustls-aws-lc-rs` |
| hyper-rustls 0.27 | `ring` | `aws-lc-rs` |
| rcgen 0.14 | `ring` | `aws_lc_rs` |
| reqwest 0.13 | none: 0.13 has no ring feature | `rustls` |
| jsonwebtoken 12 | none | `aws_lc_rs` |

rind-ring and rind-aws-lc-rs leave out a few items, so code using those fails to
build. Their READMEs list the gaps and behavior differences:
[rind-ring](https://github.com/kixel-ai/rind/blob/main/rind-ring/README.md),
[rind-aws-lc-rs](https://github.com/kixel-ai/rind/blob/main/rind-aws-lc-rs/README.md).

## Requirements

- **Rust 1.90** or newer, for rind and edition 2024. No C compiler, CMake, or NASM.
- **Browser wasm** (`wasm32-unknown-unknown`): enable ring's
  `wasm32_unknown_unknown_js` feature, or depend on
  `getrandom = { version = "0.4", features = ["wasm_js"] }`. getrandom 0.4 needs
  no `getrandom_backend` cfg here, as 0.3 did.
- **`no_std`**: a global allocator, even without the `alloc` feature, and, on a
  target getrandom 0.4 does not support, a backend set in `RUSTFLAGS`. ring's
  `less-safe-getrandom-custom-or-rdrand` feature is accepted but does nothing.
  The shims build for these targets once
  [#12](https://github.com/kixel-ai/rind-patch/pull/12) lands.

  | Target | `RUSTFLAGS` |
  | --- | --- |
  | x86_64 | `--cfg getrandom_backend="rdrand"` |
  | AArch64 with `FEAT_RNG` | `--cfg getrandom_backend="rndr" -C target-feature=+rand` |
  | Others | `--cfg getrandom_backend="custom"`, with [your own source](https://docs.rs/getrandom/0.4/#custom-backend) |
  | ESP-IDF | none: getrandom supports it |

## Troubleshooting

- **crates.io's ring or aws-lc-rs is still there.** Check that the patch is in the
  workspace root and that you ran `cargo update`. Otherwise a requirement excludes
  the shim, such as `=0.17.14` or `<1.20`: `cargo tree -i` names the crate to
  upgrade. ring 0.16 and older cannot be patched.
- **`aws-lc-fips-sys` appears.** Something enables `fips`, such as rustls's `fips`
  feature. rind is not FIPS validated and the shim has no such feature, so Cargo
  falls back to crates.io's aws-lc-rs with only a warning. Turn `fips` off, or
  keep AWS-LC if you need validation.
  [#9](https://github.com/kixel-ai/rind-patch/pull/9) makes this a compile error.
- **A crate needs AWS-LC's C library or headers.** That is unsupported: the
  `aws-lc-sys` feature is accepted but links nothing.
- **cargo-deny rejects the source or a license.** Allow this repository and the
  licenses of rind and its dependencies in `deny.toml`:

  ```toml
  [sources]
  allow-git = ["https://github.com/kixel-ai/rind-patch"]

  [licenses]
  allow = ["Apache-2.0", "BSD-3-Clause", "ISC", "MIT", "Unicode-3.0"]
  ```

## License

Apache-2.0 OR ISC OR MIT-0, at your option, as rind is:
[LICENSE-APACHE](LICENSE-APACHE), [LICENSE-ISC](LICENSE-ISC),
[LICENSE-MIT-0](LICENSE-MIT-0).
