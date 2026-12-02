# rind-patch

Crates under the names of crates.io crates, re-exporting
[rind](https://github.com/kixel-ai/rind)'s adapters, so that a binary's
`[patch.crates-io]` moves its whole dependency tree onto rind.
None is published, since crates.io has each name.

## ring

[`ring/`](ring) re-exports [rind-ring](https://crates.io/crates/rind-ring)
under ring's name and accepts every ring 0.17 feature. A binary patches
ring in its workspace's root `Cargo.toml`, then runs `cargo update -p ring`:

```toml
[patch.crates-io]
ring = { git = "https://github.com/kixel-ai/rind-patch" }
```

Every crate in the tree on ring 0.17 then builds rind-ring, including
rustls and quinn-proto on their `ring` features. The shim's version,
0.17.999, meets every ring 0.17 requirement. Where the patch is not used,
such as for an exact requirement like `=0.17.14` or before the lockfile is
updated, Cargo builds crates.io's ring and only warns, so check that
`cargo tree -i ring` prints `ring v0.17.999` from this repository alone.

rind-ring's [README](https://github.com/kixel-ai/rind/blob/main/rind-ring/README.md)
lists what it leaves out and what behaves differently from ring.

rind's own CI builds and runs a fixture through this patch, with rind-ring
from rind's checkout, so a rind-ring change is tested here before its release.

## aws-lc-rs

[`aws-lc-rs/`](aws-lc-rs) re-exports
[rind-aws-lc-rs](https://crates.io/crates/rind-aws-lc-rs) under aws-lc-rs's
name. A binary patches it in its workspace's root `Cargo.toml`, then runs
`cargo update -p aws-lc-rs`:

```toml
[patch.crates-io]
aws-lc-rs = { git = "https://github.com/moq-dev/rind-patch" }
```

The shim's version, 1.999.0, satisfies compatible aws-lc-rs 1.x requirements.
Check that `cargo tree -i aws-lc-rs` prints only `aws-lc-rs v1.999.0` from
this repository and `cargo tree -i aws-lc-sys` finds no package. An exact or
bounded requirement can keep crates.io's aws-lc-rs, as can an old lockfile.
The `aws-lc-sys` feature is accepted but links no C library. Crates requiring
AWS-LC's C library or headers are unsupported. `fips` is refused. The adapter
wipes keys and its own secret copies on drop without a feature flag.

[rind-aws-lc-rs's README](https://github.com/moq-dev/rind/blob/main/rind-aws-lc-rs/README.md)
lists its API gaps and behavior differences. s2n-quic-crypto and
jsonwebtoken's `aws_lc_rs` feature were tested with the shim in the
[consumer fixture](https://github.com/kixel-ai/rind/pull/497).
For rustls 0.23, disable its default features and use its ring provider with
the ring patch: its default AWS-LC configuration needs `tls_prf`, which the
adapter omits.

## License

Apache-2.0 OR ISC OR MIT-0, at your option, as rind is:
[LICENSE-APACHE](LICENSE-APACHE), [LICENSE-ISC](LICENSE-ISC),
[LICENSE-MIT-0](LICENSE-MIT-0).
