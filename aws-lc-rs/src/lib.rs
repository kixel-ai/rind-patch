//! [rind-aws-lc-rs](https://docs.rs/rind-aws-lc-rs) under aws-lc-rs's name,
//! so one `[patch.crates-io]` line moves a binary's aws-lc-rs 1.x tree to rind.
//! rind-aws-lc-rs's README lists the items it leaves out.

#![no_std]

#[cfg(feature = "fips")]
compile_error!("rind-aws-lc-rs does not support FIPS");

pub use rind_aws_lc_rs::*;
