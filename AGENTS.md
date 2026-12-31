`rind-patch` holds unpublished `[patch.crates-io]` shim crates (`ring/`, `aws-lc-rs/`) re-exporting [kixel-ai/rind](https://github.com/kixel-ai/rind)'s published crates.io adapters (`rind-ring`, `rind-aws-lc-rs`). See [VISION.md](VISION.md) for direction.

## Invariants

- **Thin glass shims:** `ring/` and `aws-lc-rs/` are pure `pub use` re-exports of published crates.io `rind-*` adapters (never git/path `rind`), with zero `build.rs` or custom logic beyond `aws-lc-rs`'s `fips` `compile_error!`. Fix API/behavior gaps upstream in `kixel-ai/rind`.
- **Workspace & crate-name isolation:** Keep root `[workspace]` strictly to published-name shims (`ring`, `aws-lc-rs`). Every fixture or example must define its own `[workspace]`, `publish = false`, and a `rind-patch-*` crate name—Cargo recursively scans every `Cargo.toml` in a patched git repo and indexes generic names.
- **Single `rind` series & lockstep bumps:** Keep `ring` and `aws-lc-rs` on the same `rind` major/minor series so dual-shim workspaces never compile two copies of `rind`. When bumping adapter pins, tracked upstream versions, or MSRV, update `Cargo.toml`, shim `Cargo.toml`s, `sh/drift.sh`, `README.md`, and `llms.txt` together.

## Verification & Blast Radius

- **`main` is live for downstream consumers and `kixel-ai/rind`'s `sh/patch.sh`** (which pulls `main` unpinned to test against local adapters). Prefer mechanical checks in `sh/check.sh` over prose rules.
- **Checks:** `Queue / Check` (`.github/workflows/queue.yml` -> `.github/workflows/queue-build.yml` via `kixel.quest`'s merge queue) gates `main` pre-merge. Run `just ci` locally (`sh/check.sh`, whose header lists required tools/targets) before pushing code.
- **Toolchain:** When bumping MSRV, update `flake.lock` alongside the Rust toolchain if the pinned Nix version falls behind.
- **Drift:** `just drift` (`sh/drift.sh`, `.github/workflows/drift.yml`) compares the shims against crates.io for upstream feature, default-feature, series, adapter-release, MSRV, yanked-pin, and stale-feature drift.
- **Quests:** Before any work, run `quest context` and follow it (or read https://github.com/kixel-ai/quest/blob/main/docs/context.md where `quest` is absent) unless this session already holds its rules.
