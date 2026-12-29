# [XS] Fix pre-push on no-op pushes and check no_std default features

## Goal

- `.githooks/pre-push` skips `just ci` on no-op `git push` invocations (`Everything up-to-date`, where Git calls `pre-push <remote> <url>` with 0 bytes on stdin) and falls back cleanly from `refs/remotes/$1/HEAD` to `refs/remotes/$1/main` before failing safe into `just ci`, while preserving fail-safe `just ci` fallback on missing arguments, malformed stdin lines, unresolved bases, code changes, and code-to-docs renames.
- `sh/check.sh` verifies both shims on `x86_64-unknown-none` with default features (`alloc`, `ring-io`, `ring-sig-verify`) in addition to `--no-default-features`, closing the `no_std + alloc` CI blind spot promised by `VISION.md` and `README.md`.

Non-goals: deleting `.githooks/pre-push` or wiring a `kixel.quest` merge-queue workflow here (managed org-wide via `dotfiles` `repo-settings`), dropping `sh/check.sh:59`'s `--release --features dev-tests-only` regression check, or refactoring `sh/check.sh` / `sh/drift.sh`.

## Plan

Decided 2026-12-29 (Agent, autonomous per maintainer long-term direction follow-up):
- ✅ Bundle the `.githooks/pre-push` no-op push fix (caused by [PR #32](https://github.com/kixel-ai/rind-patch/pull/32)) and the 1-line `x86_64-unknown-none` default-features `no_std` check in `sh/check.sh` into one ready `[XS]` `m0` quest rather than two separate PRs — both are small CI/verification soundness fixes that land in one `main` commit (minimizing downstream `Cargo.lock` churn per `VISION.md`) and validate together in one `just ci` run (rejected: splitting into two `m0` quests doubling `main` churn; deferring the `no_std` default-features check until `rind 0.6.0`, which leaves real `no_std + alloc` regressions unchecked today; skipping both as maintenance-mode churn, since the empty-stdin bug actively broke T3 `pull_request_create` with exit 127 and `no_std` default features are core to `VISION.md`'s first-try swap goal).
- ✅ Keep `sh/check.sh:59` (`cargo check -p aws-lc-rs --release --features dev-tests-only`) rather than pruning it — it is a low-cost regression guard for [PR #33](https://github.com/kixel-ai/rind-patch/pull/33) / [#17](https://github.com/kixel-ai/rind-patch/issues/17) (rejected: pruning it for minor build-time savings).

Root causes & evidence:
- **`.githooks/pre-push` no-op push bug ([PR #32](https://github.com/kixel-ai/rind-patch/pull/32))**: Git calls `pre-push <remote> <url>` with empty stdin (`0` bytes) whenever every pushed ref is already up-to-date (`Everything up-to-date`). Current `.githooks/pre-push:41` requires `[ "$seen" = true ]`, so empty stdin returns `1` and runs `exec just ci` on 0 pushed refs — breaking T3 `pull_request_create` (exit 127 without `cargo` on PATH) and burning ~850 MB / ~100 s on redundant `git push`es. Additionally, `.githooks/pre-push:34` only checks `refs/remotes/$1/HEAD`, printing `fatal:` noise to stderr in clones initialized with `git remote add` that lack a remote `HEAD` symref even when `refs/remotes/$1/main` exists.
- **`no_std` default-features CI gap ([PR #15](https://github.com/kixel-ai/rind-patch/pull/15))**: `ring`'s defaults (`alloc`, `dev_urandom_fallback`) and `aws-lc-rs`'s defaults (`aws-lc-sys`, `alloc`, `ring-io`, `ring-sig-verify`) do not enable `std`, and upstream `kixel-ai/rind`'s `sh/tasks/nostd.sh` checks both `--no-default-features` and `alloc`/default features on `x86_64-unknown-none`. Currently `sh/check.sh:64` only checks `--no-default-features` on `x86_64-unknown-none`, leaving `alloc` / `ring-io` / `ring-sig-verify` unchecked on bare-metal `no_std`.

Implementation steps:
1. In `.githooks/pre-push`:
   - Update the header comment on line 2 to note that no-op (`Everything up-to-date`), docs, quest, and agent-skill-only pushes skip `just ci`.
   - In `docs_only`, require Git's two arguments (`[ "$#" -eq 2 ] && [ -n "$1" ] && [ -n "$2" ] || return 1`) so manual 0-arg invocations still fail safe and run `just ci`.
   - Keep the existing single `while` loop, changing it to `while IFS=' 	' read -r local_ref local_sha remote_ref remote_sha extra || [ -n "${local_ref-}" ]; do`, and remove `seen=false` / `seen=true` / `[ "$seen" = true ]`. Truly empty 0-byte stdin exits the loop and returns `0` (skipping `just ci` for 0 pushed refs), while blank lines (`\n`) and non-newline-terminated malformed input (`"garbage"`) enter the loop and fail the existing 4-field validation (`return 1`).
   - Keep existing 4-field validation (`[ -n "$local_ref" ] && [ -n "$local_sha" ] && [ -n "$remote_ref" ] && [ -n "$remote_sha" ] && [ -z "$extra" ] || return 1`), `40|64` SHA length check, all-zeros deletion skip, `--no-renames` diff, and root-only `LICENSE-*` / allowlist checks in `check_paths`.
   - Resolve `base` with `base=$(git merge-base "$local_sha" "refs/remotes/$1/HEAD" 2>/dev/null) || base=$(git merge-base "$local_sha" "refs/remotes/$1/main" 2>/dev/null) || return 1`.
2. In `sh/check.sh`:
   - Right after line 64 (`cargo check --workspace --no-default-features --target x86_64-unknown-none`), add:
     ```bash
     RUSTFLAGS='--cfg getrandom_backend="rdrand"' \
     	cargo check --workspace --target x86_64-unknown-none
     ```
     (If a published adapter fails `x86_64-unknown-none` with default features, report the root cause on `kixel-ai/rind` rather than loosening the check.)
3. Validation:
   - Run `shellcheck .githooks/pre-push sh/check.sh`.
   - Test `.githooks/pre-push` in a temporary scratch repo under `.tmp/` (cleaned up afterward) covering:
     - 0-byte stdin with 2 args (`Everything up-to-date` no-op push) → exits 0 without running `just ci`.
     - 0-arg manual invocation with empty stdin → runs `just ci`.
     - Blank line (`\n`) and non-newline-terminated garbage (`"garbage"`) → both run `just ci`.
     - Docs-only push in a clone without `refs/remotes/origin/HEAD` but with `refs/remotes/origin/main` → exits 0 without running `just ci` or stderr noise.
     - Earlier-code-then-docs push, code-to-docs rename, and direct code push → all run `just ci`.
     - Branch deletion ref tuple (`40` zeros) → exits 0 without running `just ci`.
   - Run `just ci` (confirming both `x86_64-unknown-none` checks and all targets/consumers/examples pass).
   - Record [PR #32](https://github.com/kixel-ai/rind-patch/pull/32) via `quest pr caused-by` (`severity medium`, found by person/check — broke `pull_request_create` on already-pushed branches).

## Related

- [Bump shim pins to rind 0.6.0 adapters (rind-aws-lc-rs 1.1.0 and rind-ring 0.17.6)](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - next upstream adapter bump that will automatically benefit from `no_std` default-features coverage in `sh/check.sh`
