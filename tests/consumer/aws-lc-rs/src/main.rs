//! Consumers of aws-lc-rs moved onto rind by `[patch.crates-io]`.

use std::error::Error;
use std::io::{BufRead, BufReader, Write};
use std::net::{Ipv4Addr, TcpListener};
use std::sync::Arc;
use std::thread;

// The crate `common` tests directly.
use aws_lc_rs as backend;
use rustls::crypto::aws_lc_rs::{
    default_provider,
    kx_group::{X25519, X25519MLKEM768},
};
use rustls::version::{TLS12, TLS13};

#[path = "../../common.rs"]
mod common;

fn main() -> Result<(), Box<dyn Error>> {
    common::primitives()?;
    common::tls(default_provider(), &TLS13, X25519MLKEM768)?;
    common::tls(default_provider(), &TLS12, X25519)?;
    common::https_connector(default_provider())?;
    common::quic()?;
    jwt()?;
    https_request()
}

/// Signs and verifies an ES256 token with jsonwebtoken.
fn jwt() -> Result<(), Box<dyn Error>> {
    use aws_lc_rs::signature::{ECDSA_P256_SHA256_FIXED_SIGNING, EcdsaKeyPair, KeyPair};
    use jsonwebtoken::{Algorithm, DecodingKey, EncodingKey, Header, Validation, decode, encode};

    let alg = &ECDSA_P256_SHA256_FIXED_SIGNING;
    let pkcs8 = EcdsaKeyPair::generate_pkcs8(alg, &aws_lc_rs::rand::SystemRandom::new())?;
    let key = EcdsaKeyPair::from_pkcs8(alg, pkcs8.as_ref())?;
    let claims = serde_json::json!({"sub": "consumer"});
    let token = encode(
        &Header::new(Algorithm::ES256),
        &claims,
        &EncodingKey::from_ec_der(pkcs8.as_ref()),
    )?;

    // Test the signature without depending on the wall clock.
    let mut validation = Validation::new(Algorithm::ES256);
    validation.required_spec_claims.clear();
    validation.validate_exp = false;
    let public = DecodingKey::from_ec_der(key.public_key().as_ref());
    let decoded = decode::<serde_json::Value>(&token, &public, &validation)?;
    assert_eq!(decoded.claims, claims);

    let payload = token.split('.').nth(1).ok_or("the token has no claims")?;
    let altered = token.replacen(payload, "e30", 1);
    assert!(decode::<serde_json::Value>(&altered, &public, &validation).is_err());
    println!("jsonwebtoken signed and verified ES256");
    Ok(())
}

/// Fetches a page over loopback HTTPS with reqwest's own default provider.
fn https_request() -> Result<(), Box<dyn Error>> {
    let identity = common::Identity::generate()?;
    let certificate = reqwest::Certificate::from_der(&identity.cert)?;
    let config = Arc::new(identity.server_config(default_provider(), &TLS13)?);
    let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, 0))?;
    let addr = listener.local_addr()?;

    let server = thread::spawn(move || -> std::io::Result<()> {
        let (tcp, _) = listener.accept()?;
        let conn = rustls::ServerConnection::new(config).map_err(std::io::Error::other)?;
        let mut stream = BufReader::new(rustls::StreamOwned::new(conn, tcp));
        let mut line = String::new();
        while line != "\r\n" {
            line.clear();
            if stream.read_line(&mut line)? == 0 {
                return Err(std::io::ErrorKind::UnexpectedEof.into());
            }
        }
        let stream = stream.get_mut();
        stream
            .write_all(b"HTTP/1.1 200 OK\r\ncontent-length: 4\r\nconnection: close\r\n\r\npong")?;
        stream.conn.send_close_notify();
        stream.flush()
    });

    let body = reqwest::blocking::Client::builder()
        .no_proxy()
        .resolve("localhost", addr)
        .tls_certs_only([certificate])
        .build()?
        .get(format!("https://localhost:{}/", addr.port()))
        .send()?
        .error_for_status()?
        .text()?;
    server.join().map_err(|_| "the HTTPS server panicked")??;
    assert_eq!(body, "pong");
    println!("reqwest fetched a page over HTTPS");
    Ok(())
}
