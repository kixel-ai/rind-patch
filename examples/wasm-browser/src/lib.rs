//! Draws browser randomness through both patched crypto crates.

/// Returns a random byte drawn through ring and aws-lc-rs, or -1 on failure.
#[unsafe(no_mangle)]
pub extern "C" fn random_byte() -> i32 {
    draw().map_or(-1, i32::from)
}

fn draw() -> Option<u8> {
    use aws_lc_rs::rand::SecureRandom as _;
    use ring::rand::SecureRandom as _;

    let (mut a, mut b) = ([0], [0]);
    ring::rand::SystemRandom::new().fill(&mut a).ok()?;
    aws_lc_rs::rand::SystemRandom::new().fill(&mut b).ok()?;
    Some(a[0] ^ b[0])
}
