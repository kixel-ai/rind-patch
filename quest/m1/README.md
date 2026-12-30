# m1: Daily drift monitoring and rind 0.6.0 / 1.20 parity

## Goal

Catch upstream `ring`, `aws-lc-rs`, and adapter drift daily (including yanked pins and stale shim features) without over-engineered test harnesses or third-party alert noise, and bump both shims' minimum adapter pins in lockstep once upstream `rind 0.6.0` ships `aws-lc-rs 1.20.0` parity.
