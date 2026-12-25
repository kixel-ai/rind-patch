//! Checks both fixtures run, each through its own `crate::backend` and rustls provider.

use std::error::Error;
use std::io::{Read, Write};
use std::net::{Ipv6Addr, SocketAddr};
use std::sync::Arc;
use std::time::Instant;

use bytes::BytesMut;
use quinn_proto::{
    Connection, ConnectionHandle, DatagramEvent, Endpoint, EndpointConfig, Event, Transmit,
};
use rustls::crypto::{CryptoProvider, SupportedKxGroup};
use rustls::pki_types::{CertificateDer, PrivatePkcs8KeyDer};
use rustls::{ClientConnection, RootCertStore, ServerConnection, SupportedProtocolVersion};

use crate::backend::{aead, rand, signature};

const SERVER: SocketAddr = SocketAddr::new(std::net::IpAddr::V6(Ipv6Addr::LOCALHOST), 4433);
const CLIENT: SocketAddr = SocketAddr::new(std::net::IpAddr::V6(Ipv6Addr::LOCALHOST), 4434);

/// Generates a key, signs, and seals with the backend's own API.
pub fn primitives() -> Result<(), Box<dyn Error>> {
    use signature::KeyPair;

    let rng = rand::SystemRandom::new();
    let message = b"message";

    let pkcs8 = signature::Ed25519KeyPair::generate_pkcs8(&rng)?;
    let key = signature::Ed25519KeyPair::from_pkcs8(pkcs8.as_ref())?;
    let sig = key.sign(message);
    let public = signature::UnparsedPublicKey::new(&signature::ED25519, key.public_key().as_ref());
    public.verify(message, sig.as_ref())?;
    assert!(public.verify(b"altered", sig.as_ref()).is_err());

    let mut secret = [0; 32];
    rand::SecureRandom::fill(&rng, &mut secret)?;
    for alg in [&aead::AES_256_GCM, &aead::CHACHA20_POLY1305] {
        let key = aead::LessSafeKey::new(aead::UnboundKey::new(alg, &secret)?);
        let nonce = || aead::Nonce::assume_unique_for_key([0; aead::NONCE_LEN]);
        let mut sealed = message.to_vec();
        key.seal_in_place_append_tag(nonce(), aead::Aad::from(b"aad"), &mut sealed)?;
        let mut altered = sealed.clone();
        altered[0] ^= 1;
        assert!(
            key.open_in_place(nonce(), aead::Aad::from(b"aad"), &mut altered)
                .is_err()
        );
        let opened = key.open_in_place(nonce(), aead::Aad::from(b"aad"), &mut sealed)?;
        assert_eq!(opened, message);
    }
    println!("signatures and AEADs round-tripped");
    Ok(())
}

/// A self-signed `localhost` certificate from rcgen.
pub struct Identity {
    pub cert: CertificateDer<'static>,
    key: PrivatePkcs8KeyDer<'static>,
}

impl Identity {
    pub fn generate() -> Result<Self, rcgen::Error> {
        let certified = rcgen::generate_simple_self_signed(["localhost".to_owned()])?;
        Ok(Self {
            cert: certified.cert.der().clone(),
            key: certified.signing_key.serialize_der().into(),
        })
    }

    pub fn server_config(
        self,
        provider: CryptoProvider,
        version: &'static SupportedProtocolVersion,
    ) -> Result<rustls::ServerConfig, rustls::Error> {
        rustls::ServerConfig::builder_with_provider(Arc::new(provider))
            .with_protocol_versions(&[version])?
            .with_no_client_auth()
            .with_single_cert(vec![self.cert], self.key.into())
    }

    fn roots(&self) -> Result<RootCertStore, rustls::Error> {
        let mut roots = RootCertStore::empty();
        roots.add(self.cert.clone())?;
        Ok(roots)
    }
}

/// Completes a rustls handshake in memory and sends data over it.
pub fn tls(
    provider: CryptoProvider,
    version: &'static SupportedProtocolVersion,
    group: &'static dyn SupportedKxGroup,
) -> Result<(), Box<dyn Error>> {
    let provider = CryptoProvider {
        kx_groups: vec![group],
        ..provider
    };
    let identity = Identity::generate()?;
    let client_config = rustls::ClientConfig::builder_with_provider(Arc::new(provider.clone()))
        .with_protocol_versions(&[version])?
        .with_root_certificates(identity.roots()?)
        .with_no_client_auth();
    let server_config = identity.server_config(provider, version)?;
    let mut client = ClientConnection::new(Arc::new(client_config), "localhost".try_into()?)?;
    let mut server = ServerConnection::new(Arc::new(server_config))?;

    client.writer().write_all(b"ping")?;
    for _ in 0..8 {
        let mut wire = Vec::new();
        client.write_tls(&mut wire)?;
        server.read_tls(&mut wire.as_slice())?;
        server.process_new_packets()?;
        wire.clear();
        server.write_tls(&mut wire)?;
        client.read_tls(&mut wire.as_slice())?;
        client.process_new_packets()?;
    }
    assert!(!client.is_handshaking() && !server.is_handshaking());
    assert_eq!(client.protocol_version(), Some(version.version));
    let negotiated = client.negotiated_key_exchange_group();
    assert_eq!(negotiated.map(|g| g.name()), Some(group.name()));
    let mut received = [0; 4];
    server.reader().read_exact(&mut received)?;
    assert_eq!(&received, b"ping");
    println!(
        "rustls completed {:?} over {:?}",
        version.version,
        group.name()
    );
    Ok(())
}

/// Builds hyper-rustls's connector on the provider.
pub fn https_connector(provider: CryptoProvider) -> Result<(), Box<dyn Error>> {
    let config = rustls::ClientConfig::builder_with_provider(Arc::new(provider))
        .with_safe_default_protocol_versions()?
        .with_root_certificates(Identity::generate()?.roots()?)
        .with_no_client_auth();
    let _connector = hyper_rustls::HttpsConnectorBuilder::new()
        .with_tls_config(config)
        .https_only()
        .enable_http1()
        .build();
    println!("hyper-rustls built a connector");
    Ok(())
}

/// Completes a quinn-proto handshake in memory, on the provider its features choose.
pub fn quic() -> Result<(), Box<dyn Error>> {
    let identity = Identity::generate()?;
    let client_config =
        quinn_proto::ClientConfig::with_root_certificates(Arc::new(identity.roots()?))?;
    let server_config =
        quinn_proto::ServerConfig::with_single_cert(vec![identity.cert], identity.key.into())?;

    let now = Instant::now();
    let endpoint_config = Arc::new(EndpointConfig::default());
    let mut server = Endpoint::new(
        endpoint_config.clone(),
        Some(Arc::new(server_config)),
        true,
        None,
    );
    let mut client = Endpoint::new(endpoint_config, None, true, None);
    let mut client_side = client.connect(now, client_config, SERVER, "localhost")?;
    let mut server_side: Option<(ConnectionHandle, Connection)> = None;
    let (mut client_up, mut server_up, mut retried) = (false, false, false);

    for _ in 0..16 {
        for datagram in drain(&mut client, &mut client_side, now) {
            let mut buf = Vec::new();
            let mut reply: Option<Transmit> = None;
            match server.handle(now, CLIENT, None, None, datagram, &mut buf) {
                // A Retry runs quinn's address-validation token and Retry tag, both backend calls.
                Some(DatagramEvent::NewConnection(incoming))
                    if !incoming.remote_address_validated() =>
                {
                    reply = Some(server.retry(incoming, &mut buf)?);
                    retried = true;
                }
                Some(DatagramEvent::NewConnection(incoming)) => {
                    let accepted = server.accept(incoming, now, &mut buf, None);
                    server_side = Some(accepted.map_err(|e| e.cause)?);
                }
                Some(DatagramEvent::ConnectionEvent(_, event)) => {
                    let (_, conn) = server_side.as_mut().ok_or("event before accept")?;
                    conn.handle_event(event);
                }
                Some(DatagramEvent::Response(transmit)) => reply = Some(transmit),
                None => {}
            }
            if let Some(transmit) = reply {
                deliver(&mut client, &mut client_side.1, &buf[..transmit.size], now);
            }
        }
        if let Some(side) = server_side.as_mut() {
            for datagram in drain(&mut server, side, now) {
                deliver(&mut client, &mut client_side.1, &datagram, now);
            }
            server_up |= connected(&mut side.1)?;
        }
        client_up |= connected(&mut client_side.1)?;
        if client_up && server_up {
            assert!(retried, "the handshake skipped the Retry");
            println!("quinn-proto completed a handshake with a Retry");
            return Ok(());
        }
    }
    Err("the QUIC handshake did not complete".into())
}

/// Passes the connection's pending events to its endpoint, then returns every datagram it sends.
fn drain(
    endpoint: &mut Endpoint,
    (handle, conn): &mut (ConnectionHandle, Connection),
    now: Instant,
) -> Vec<BytesMut> {
    while let Some(event) = conn.poll_endpoint_events() {
        if let Some(event) = endpoint.handle_event(*handle, event) {
            conn.handle_event(event);
        }
    }
    let mut out = Vec::new();
    let mut buf = Vec::new();
    while let Some(transmit) = conn.poll_transmit(now, 1, &mut buf) {
        out.push(BytesMut::from(&buf[..transmit.size]));
        buf.clear();
    }
    out
}

/// Passes one datagram from the server to the client's connection.
fn deliver(endpoint: &mut Endpoint, conn: &mut Connection, datagram: &[u8], now: Instant) {
    let mut buf = Vec::new();
    if let Some(DatagramEvent::ConnectionEvent(_, event)) =
        endpoint.handle(now, SERVER, None, None, datagram.into(), &mut buf)
    {
        conn.handle_event(event);
    }
}

/// Whether the connection just finished its handshake, failing if it was lost.
fn connected(conn: &mut Connection) -> Result<bool, Box<dyn Error>> {
    let mut up = false;
    while let Some(event) = conn.poll() {
        match event {
            Event::Connected => up = true,
            Event::ConnectionLost { reason } => return Err(reason.into()),
            _ => {}
        }
    }
    Ok(up)
}
