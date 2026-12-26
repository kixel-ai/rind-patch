# [S] Simplify consumer swap verification UX and enforce doc-to-manifest parity

## Goal

`README.md` and `llms.txt` give engineers and coding agents an unambiguous, script-safe swap verification step (replacing the four `cargo tree -i` commands where both "cleanly absent" and "leaked crates.io duplicate" exit with status 101), and `sh/check.sh` executes that documented verification check against the repo's examples/consumer fixtures and verifies that `README.md` and `llms.txt` stay in sync with workspace manifests, `sh/drift.sh`, `examples/*`, and `tests/consumer/*`.

Non-goals: templating or code-generating prose in `README.md`/`llms.txt`, duplicating [kixel-ai/rind-patch#21](https://github.com/kixel-ai/rind-patch/issues/21) (`cargo-deny` checks) or [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) (generating shim manifests from `rind-*` metadata), or rewriting the `README.md` route picker and troubleshooting narrative beyond the swap verification step.

## Plan

1. **Simplify the swap verification step in `README.md` and `llms.txt`**:
   - Update Step 3 in `README.md` and the matching verification block in `llms.txt` according to the settled `## Waiting` choice below, removing the ambiguous exit-101 "did not match any packages / nothing to print vs ambiguous" interpretation table.
   - Clarify Step 2 (`cargo update`) so a single-backend workspace does not hit Cargo's unmatched package-spec error when copy-pasting both `-p ring` and `-p aws-lc-rs`.

2. **Execute the documented verification check in `sh/check.sh`**:
   - Run the exact documented consumer verification command against `examples/binary-workspace`, `tests/consumer/ring`, and `tests/consumer/aws-lc-rs` inside `sh/check.sh` (verifying that each prints only the expected patched shim version(s) and zero `aws-lc-sys`, `aws-lc-fips-sys`, or crates.io `ring`/`aws-lc-rs` versions).

3. **Enforce manifest-to-doc parity in `sh/check.sh`**:
   - Using the root workspace `cargo metadata` already fetched by `sh/check.sh`, `TRACKED_AWS_LC_RS_MINOR` in `sh/drift.sh`, the `examples/*/` directories on disk, and the consumer dependencies in `tests/consumer/*/Cargo.toml`, assert that `README.md` and `llms.txt` stay in lockstep on:
     - Both shim versions (`ring` `0.17.999`, `aws-lc-rs` `1.999.0`)
     - Workspace MSRV (`rust-version = "1.90"`)
     - Tracked `aws-lc-rs` minor (`1.19` until bumped)
     - Every `examples/*/` directory linked in both `README.md` and `llms.txt`
     - Tested consumer crate major versions in `README.md`'s compatibility table (`rustls`, `quinn`/`quinn-proto`, `hyper-rustls`, `rcgen`, `reqwest`, `jsonwebtoken`) matching `tests/consumer/*/Cargo.toml`
   - Keep the assertions structural and data-driven (checking exact version/name tokens rather than brittle full-sentence regexes) so normal prose edits do not break CI while forgotten bumps fail loud.

4. **Verify**:
   - Run `just ci` and confirm the documented verification check and doc-parity checks pass cleanly, and temporarily perturbing a shim version, MSRV, tracked minor, or example link fails `sh/check.sh` with a clear message.

## Waiting

- Maintainer: How should `README.md` and `llms.txt` instruct consumers and coding agents to verify their `[patch.crates-io]` swap?
  - Single `cargo tree` + `grep`/`sort` command (`cargo tree --workspace --target all -e normal,build --prefix none --format '{p}' | grep -E '^(ring|aws-lc-(rs|sys|fips-sys)) ' | sort -u`) with a one-line PowerShell `Select-String` note (Recommended) - replaces four exit-101-ambiguous `cargo tree -i` runs with one exit-0 pass that separates patched shims from leaked crates.io versions and skips inactive weak `ring?/alloc` deps without requiring `jq`
  - Single `cargo metadata --format-version 1 | jq` query - machine-exact JSON source verification matching `sh/check.sh` and directly reusable as a CI gate, but requires `jq` on consumer machines
  - Keep the four `cargo tree -i` commands and add `sh/check.sh` doc-parity checks only - stays pure-Cargo across all shells, but keeps exit-101 ambiguity between "cleanly absent" and "leaked crates.io duplicate"

## Related

- [Unify sh/check.sh workspace harness and share one CARGO_TARGET_DIR](/quest/m1/unify-check-harness-and-shared-target-dir.md) - also refactors `sh/check.sh`
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - updates tracked `aws-lc-rs` minor in `sh/drift.sh` and `README.md`
- [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) - also eliminates manual tracked-version drift
