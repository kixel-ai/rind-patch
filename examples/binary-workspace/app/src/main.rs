//! Drives rustls, quinn-proto, and reqwest through the patched crypto crates.

use std::sync::Arc;

use rustls::{ClientConfig, RootCertStore, crypto::CryptoProvider};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    // rustls's `ring` provider, on the ring shim.
    #[expect(
        deprecated,
        reason = "rustls prefers providers with post-quantum key exchange"
    )]
    let ring = Arc::new(rustls::crypto::ring::default_provider());
    exchange_keys(&ring)?;
    client_config(ring.clone())?;

    // quinn-proto's `rustls-ring` feature, on the same shim.
    let tls = ClientConfig::builder_with_provider(ring)
        .with_protocol_versions(&[&rustls::version::TLS13])?
        .with_root_certificates(RootCertStore::empty())
        .with_no_client_auth();
    let quic = quinn_proto::crypto::rustls::QuicClientConfig::try_from(tls)?;
    quinn_proto::ClientConfig::new(Arc::new(quic));

    // rustls's `aws_lc_rs` provider, on the aws-lc-rs shim.
    let aws_lc_rs = Arc::new(rustls::crypto::aws_lc_rs::default_provider());
    exchange_keys(&aws_lc_rs)?;
    let tls = client_config(aws_lc_rs)?;

    // reqwest, which uses the aws-lc-rs provider.
    reqwest::Client::builder()
        .tls_backend_preconfigured(tls)
        .build()?;

    println!("ring and aws-lc-rs both run on rind");
    Ok(())
}

/// Builds a client that offers TLS 1.2 and TLS 1.3.
fn client_config(provider: Arc<CryptoProvider>) -> Result<ClientConfig, rustls::Error> {
    Ok(ClientConfig::builder_with_provider(provider)
        .with_protocol_versions(rustls::ALL_VERSIONS)?
        .with_root_certificates(RootCertStore::empty())
        .with_no_client_auth())
}

/// Runs each of the provider's key exchanges against itself.
fn exchange_keys(provider: &CryptoProvider) -> Result<(), rustls::Error> {
    for group in &provider.kx_groups {
        let client = group.start()?;
        let server = group.start_and_complete(client.pub_key())?;
        let secret = client.complete(&server.pub_key)?;
        assert_eq!(secret.secret_bytes(), server.secret.secret_bytes());
    }
    Ok(())
}
