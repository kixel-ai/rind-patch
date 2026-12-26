# [S] Simplify consumer swap verification UX and enforce doc-to-manifest parity

## Goal

`README.md` and `llms.txt` give engineers and coding agents an unambiguous, script-safe swap verification step (replacing the four `cargo tree -i` commands where both "cleanly absent" and "leaked crates.io duplicate" exit with status 101), and `sh/check.sh` executes that documented verification check against the repo's examples/consumer fixtures and verifies that `README.md` and `llms.txt` stay in sync with workspace manifests, `sh/drift.sh`, `examples/*`, and `tests/consumer/*`.

Non-goals: templating or code-generating prose in `README.md`/`llms.txt`, duplicating [kixel-ai/rind-patch#21](https://github.com/kixel-ai/rind-patch/issues/21) (`cargo-deny` checks) or [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) (generating shim manifests from `rind-*` metadata), or rewriting the `README.md` route picker and troubleshooting narrative beyond the swap verification step.

## Plan

Settled design (no open `## Waiting` choices):
- ✅ Replace the four `cargo tree -i` verification commands in `README.md` and `llms.txt` with one `cargo tree --workspace --target all -e normal,build --prefix none --format '{p}' | grep -E '^(ring|aws-lc-(rs|sys|fips-sys)) ' | sed 's/ (\*)$//' | sort -u` command plus a one-line PowerShell equivalent (`Select-String` + `-replace ' \(\*\)$',''` + `Sort-Object -Unique`) for Windows — eliminates four multi-target walks whose exit code `101` conflates "cleanly absent" with "leaked crates.io duplicate (`ambiguous`)", strips Cargo's repeat-visit `(*)` suffix before deduplicating so one patched shim never prints twice, automatically skips inactive weak `ring?/alloc` deps without confusing `nothing to print` output, matches the `cargo tree --prefix none --format '{p}'` pattern `sh/check.sh` already uses, and avoids requiring `jq` on consumer machines (rejected: requiring `jq` via `cargo metadata --format-version 1 | jq`; keeping four ambiguous exit-101 `cargo tree -i` commands; `--no-dedupe`, which expands large multi-target trees unnecessarily).

1. **Simplify the swap verification step in `README.md` and `llms.txt`**:
   - Replace Step 3 in `README.md` and the matching verification block in `llms.txt` with the single `cargo tree ... | grep -E '^(ring|aws-lc-(rs|sys|fips-sys)) ' | sed 's/ (\*)$//' | sort -u` check (and a one-line PowerShell `Select-String '^(ring|aws-lc-(rs|sys|fips-sys)) ' | ForEach-Object { $_.Line -replace ' \(\*\)$','' } | Sort-Object -Unique` note for Windows), showing the exact expected output (`ring v0.17.999` and/or `aws-lc-rs v1.999.0` from `rind-patch`, with no crates.io version or `aws-lc-sys`/`aws-lc-fips-sys` lines) and removing the exit-101 "did not match any packages / nothing to print vs ambiguous" interpretation table.
   - Clarify Step 2 (`cargo update`) to show running `cargo update -p ring` and/or `cargo update -p aws-lc-rs` for whichever crate(s) exist in `Cargo.lock` so single-backend workspaces do not hit Cargo's unmatched package-spec error on copy-paste.

2. **Execute the documented verification check in `sh/check.sh`**:
   - Run the exact documented `--target all` verification pipeline inside `sh/check.sh` against `examples/binary-workspace` (passing `"${patch[@]}"` so Cargo tests this checkout's local shims instead of fetching GitHub `main`) and `tests/consumer/ring`, asserting each prints only the expected patched shim line(s) with no duplicate `(*)` lines and zero `aws-lc-sys`, `aws-lc-fips-sys`, or crates.io `ring`/`aws-lc-rs` versions (keep `tests/consumer/aws-lc-rs` on its existing host-target `cargo tree` check, since that single-shim fixture intentionally patches only `aws-lc-rs` while `quinn-proto` depends on `ring` on `wasm32-unknown-unknown`; use `|| true` or explicit non-empty output assertions in script checks so an unexpected empty match fails loud on the expected output comparison).

3. **Enforce manifest-to-doc parity in `sh/check.sh`**:
   - Using the root workspace `cargo metadata` already fetched by `sh/check.sh`, `TRACKED_AWS_LC_RS_MINOR` in `sh/drift.sh`, the `examples/*/` directories on disk, and the consumer dependencies in `tests/consumer/*/Cargo.toml`, assert that:
     - Both `README.md` and `llms.txt` stay in lockstep on shim versions (`ring` `0.17.999`, `aws-lc-rs` `1.999.0`), workspace MSRV (`rust-version = "1.90"`), and every `examples/*/` directory link
     - `README.md` stays in lockstep on tracked `aws-lc-rs` minor (`1.19` until bumped; `llms.txt` intentionally omits it so [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md) does not have to edit `llms.txt`) and tested consumer crate major versions (`rustls`, `quinn`/`quinn-proto`, `hyper-rustls`, `rcgen`, `reqwest`, `jsonwebtoken`) matching `tests/consumer/*/Cargo.toml`
   - Keep the assertions structural and data-driven (checking exact version/name tokens rather than brittle full-sentence regexes) so normal prose edits do not break CI while forgotten bumps fail loud.

4. **Verify**:
   - Run `just ci` and confirm the documented verification check and doc-parity checks pass cleanly, and temporarily perturbing a shim version, MSRV, tracked minor, or example link fails `sh/check.sh` with a clear message.

## Related

- [Unify sh/check.sh workspace harness and share one CARGO_TARGET_DIR](/quest/m1/unify-check-harness-and-shared-target-dir.md) - also refactors `sh/check.sh`
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - updates tracked `aws-lc-rs` minor in `sh/drift.sh` and `README.md`
- [kixel-ai/rind-patch#22](https://github.com/kixel-ai/rind-patch/issues/22) - also eliminates manual tracked-version drift
