# [XS] Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity

## Goal

`aws-lc-rs/Cargo.toml` requires the `rind-aws-lc-rs` crates.io release that provides `aws-lc-rs 1.20.0` API parity, `tests/consumer/aws-lc-rs/` exercises `1.20.0` APIs through the patch, and `README.md` plus `sh/drift.sh` reflect `1.20` as tracked.

Non-goals: implementing `aws-lc-rs 1.20.0` APIs inside `rind-patch` (all adapter code lives in `kixel-ai/rind`).

## Plan

- Bump `rind-aws-lc-rs` in `aws-lc-rs/Cargo.toml` to the crates.io release resolving [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870).
- Add a smoke test in `tests/consumer/aws-lc-rs/` covering `aws-lc-rs 1.20.0` additions (`aead::LessSafeKey::seal_out_of_place_append`, non-`'static` `RsaKeyPair::sign`, `EcdsaKeyPair::with_algorithm`, `PqdsaKeyPair::seed`).
- Update `README.md`'s compatibility matrix and `sh/drift.sh`'s tracked `aws-lc-rs` minor version (if landed) from `1.19` to `1.20`.
- Run `just ci` and confirm zero crates.io `aws-lc-rs` / `aws-lc-sys` resolution.

## Waiting

- kixel-ai/rind: [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870) — wait for `rind-aws-lc-rs` to ship `aws-lc-rs 1.20.0` API parity on crates.io (check `curl -sfL https://crates.io/api/v1/crates/rind-aws-lc-rs | jq -r .crate.max_stable_version` and verify `seal_out_of_place_append` and `EcdsaKeyPair::with_algorithm` are present).

## Related

- [Add no_std, wasm32, and downstream consumer matrix checks to CI](/quest/m0/consumer-ci-and-target-checks.md) - owns `tests/consumer/aws-lc-rs/`
- [Rewrite README as a 5-minute swap guide with compatibility matrix, examples, and llms.txt](/quest/m1/swap-guide-examples-and-llms-txt.md) - owns the `README.md` compatibility matrix
- [Add scheduled upstream feature and version drift check](/quest/m1/upstream-drift-monitor.md) - owns `TRACKED_AWS_LC_RS_MINOR`
