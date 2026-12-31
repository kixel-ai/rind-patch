# [XS] Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)

## Goal

`aws-lc-rs/Cargo.toml` requires the `rind-aws-lc-rs` crates.io release (`1.1.0`+, on `rind 0.6.0`) that provides `aws-lc-rs 1.20.0` API parity and `ring/Cargo.toml` requires the matching `rind-ring` crates.io release (`0.17.6`+, on `rind 0.6.0`) in one coordinated `main` commit, `tests/consumer/aws-lc-rs/` exercises `1.20.0` APIs through the patch, `sh/check.sh` links `examples/wasm-browser`'s `wasm32-unknown-unknown` `cdylib`, and `README.md`, `llms.txt`, and `sh/drift.sh` reflect `1.20` as tracked with `just drift` reporting `No drift`.

Non-goals: implementing `aws-lc-rs 1.20.0` or `ring` APIs inside `rind-patch` (all adapter code lives in `kixel-ai/rind`), or refactoring `sh/check.sh` / `sh/drift.sh` beyond building `examples/wasm-browser`.

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Combine `rind-aws-lc-rs 1.1.0` (`aws-lc-rs 1.20.0` parity) and `rind-ring 0.17.6` (`rind 0.6.0`) into this single release-bump quest (keeping the path `quest/m1/bump-rind-aws-lc-rs-1-20.md` to match `sh/drift.sh:14`), include `llms.txt:30`, and switch `## Waiting` to `index.crates.io` + [kixel-ai/rind#3122](https://github.com/kixel-ai/rind/pull/3122) — avoids dual `rind 0.5` + `0.6` builds in dual-shim workspaces, keeps `just drift` green immediately, and limits downstream `Cargo.lock` churn to one `main` commit (rejected: keeping this quest `aws-lc-rs`-only with a separate `rind-ring 0.17.6` quest; leaving `quest/` untouched until publication).

Decided 2026-12-31 (Orchestrator, `/quest-plan`):
- ✅ Fold `cargo build` for `examples/wasm-browser` into this quest so `sh/check.sh` exercises codegen and `rust-lld` linking of the `wasm32-unknown-unknown` `cdylib` against `rind 0.6.0` (rejected: opening a separate pre-release quest that would add another `main` commit and churn unpinned downstream `Cargo.lock`s; leaving `examples/wasm-browser` at `cargo clippy` metadata-only checks).

Implementation steps:
- Bump `rind-aws-lc-rs` in `aws-lc-rs/Cargo.toml` to the published `1.1.0`+ release resolving [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870) (update its pin comment for `rind 0.6` / `aws-lc-rs 1.20.0` parity), and bump `rind-ring` in `ring/Cargo.toml` to the published `0.17.6`+ release on `rind 0.6.0` (update its pin comment from `0.17.5` / `rind 0.5` / `rind-rustls 0.23.5` to the published versions).
- Update the `rind 0.5` comment at `Cargo.toml:9` to `rind 0.6`; if either published adapter's `rust-version` exceeds `1.90`, also bump workspace `rust-version` in `Cargo.toml` plus the MSRV lines in `README.md` and `llms.txt` (and refresh `flake.lock` if the pinned Nix Rust toolchain is below the new MSRV).
- Add a smoke test in `tests/consumer/aws-lc-rs/` covering `aws-lc-rs 1.20.0` additions (`aead::LessSafeKey::seal_out_of_place_append`, non-`'static` `RsaKeyPair::sign`, `EcdsaKeyPair::with_algorithm`, `PqdsaKeyPair::seed`).
- In `sh/check.sh`, run `cargo build "${patch[@]}"` in `examples/wasm-browser` alongside `examples/binary-workspace`'s `cargo run` so the `wasm32-unknown-unknown` `cdylib` is generated and linked against `rind 0.6.0`.
- Update `README.md`'s compatibility matrix (`aws-lc-rs` `1.19` → `1.20` and remove the `#2870` caveat), remove the stale `1.19` / `1.20.0` / `#2870` pitfall from `llms.txt`, bump `TRACKED_AWS_LC_RS_MINOR` in `sh/drift.sh` from `1.19` to `1.20`, and clear `KNOWN_AWS_LC_RS_MINOR` (removing its `#2870` comment).
- Run `just ci` and `just drift`, confirming zero crates.io `aws-lc-rs` / `aws-lc-sys` resolution everywhere, zero crates.io `ring` resolution in `tests/consumer/ring` and `examples/*` (and `ring` not built for the host in `tests/consumer/aws-lc-rs`, as `sh/check.sh` checks), a single `rind` series in dual-shim examples (`examples/binary-workspace`, `examples/wasm-browser`), and `No drift`.

## Waiting

- kixel-ai/rind: [kixel-ai/rind#3122](https://github.com/kixel-ai/rind/pull/3122) (releasing `rind 0.6.0`, `rind-aws-lc-rs 1.1.0` with [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870) / [kixel-ai/rind#2933](https://github.com/kixel-ai/rind/pull/2933) `aws-lc-rs 1.20.0` parity, and `rind-ring 0.17.6`) — wait for both `rind-aws-lc-rs` (`>= 1.1.0`) and `rind-ring` (`>= 0.17.6`) to publish on crates.io (check `curl -sfL https://index.crates.io/ri/nd/rind-aws-lc-rs | jq -sr '[.[] | select((.yanked | not) and (.vers | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")))] | max_by(.vers | split(".") | map(tonumber)) | .vers'` and `curl -sfL https://index.crates.io/ri/nd/rind-ring | jq -sr '[.[] | select((.yanked | not) and (.vers | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")))] | max_by(.vers | split(".") | map(tonumber)) | .vers'`, and verify `seal_out_of_place_append` and `EcdsaKeyPair::with_algorithm` are present).
