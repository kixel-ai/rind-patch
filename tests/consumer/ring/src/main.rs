//! Consumers of ring moved onto rind by `[patch.crates-io]`.

use std::error::Error;

// The crate `common` tests directly.
use ring as backend;
use rustls::crypto::{CryptoProvider, ring::kx_group::X25519};
use rustls::version::{TLS12, TLS13};

#[path = "../../common.rs"]
mod common;

fn main() -> Result<(), Box<dyn Error>> {
    common::primitives()?;
    common::tls(provider(), &TLS13, X25519)?;
    common::tls(provider(), &TLS12, X25519)?;
    common::https_connector(provider())?;
    common::quic()
}

#[expect(
    deprecated,
    reason = "rustls steers new users to aws-lc-rs, but ring's users are what this checks"
)]
fn provider() -> CryptoProvider {
    rustls::crypto::ring::default_provider()
}
