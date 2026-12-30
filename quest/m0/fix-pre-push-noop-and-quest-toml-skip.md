# [XS] Fix pre-push on no-op pushes and ignore quest.toml in build.yml

## Goal

- `.githooks/pre-push` skips `just ci` on no-op `git push` invocations (`Everything up-to-date`, where Git calls `pre-push <remote> <url>` with 0 bytes on stdin), falls back cleanly from `refs/remotes/$1/HEAD` to `refs/remotes/$1/main` before failing safe into `just ci`, and treats root `quest.toml` as non-code alongside docs/quests/skills—while preserving fail-safe `just ci` fallback on missing arguments, malformed stdin lines, unresolved bases, code changes, and code-to-docs renames.
- `.github/workflows/build.yml` adds `'quest.toml'` to `on.push.paths-ignore` so `quest.toml`-only commits no longer trigger full Rust CI runs (as happened in [PR #36](https://github.com/kixel-ai/rind-patch/pull/36)).

Non-goals: touching `sh/check.sh` (all `no_std` and mechanical target checks live in `/quest/m0/mechanical-shim-and-target-gates.md` so these quests touch separate files except non-overlapping hunks of `.github/workflows/build.yml`), adding `queue.yml` / `flake.nix` (`/quest/m0/add-merge-queue-workflows-and-flake.md`), or deleting `.githooks/pre-push` before the merge queue is live (`/quest/m0/retire-pre-push-hook.md`).

## Plan

Decided 2026-12-29 (Agent, `/quest-plan` decoupling):
- ✅ Keep this interim stopgap strictly focused on `.githooks/pre-push` and `.github/workflows/build.yml`'s `paths-ignore` (`quest.toml`), moving the `x86_64-unknown-none` default-features `no_std` check into `/quest/m0/mechanical-shim-and-target-gates.md` and pulling the `quest.toml` allowlist out of `/quest/m0/add-merge-queue-workflows-and-flake.md` — unblocks T3 `pull_request_create` immediately while keeping `.githooks/pre-push`, `sh/check.sh`, and the new merge-queue/flake files cleanly separated (only non-overlapping hunks of `.github/workflows/build.yml` are shared with `mechanical-shim-and-target-gates.md`) (rejected: touching `sh/check.sh` and `.githooks/pre-push` across multiple overlapping `m0` quests).

Root cause & evidence:
- **`.githooks/pre-push` no-op push bug ([PR #32](https://github.com/kixel-ai/rind-patch/pull/32))**: Git calls `pre-push <remote> <url>` with empty stdin (`0` bytes) whenever every pushed ref is already up-to-date (`Everything up-to-date`). Current `.githooks/pre-push:41` requires `[ "$seen" = true ]`, so empty stdin returns `1` and runs `exec just ci` on 0 pushed refs — breaking T3 `pull_request_create` (exit 127 without `cargo` on PATH) and burning ~850 MB / ~100 s on redundant `git push`es. Additionally, `.githooks/pre-push:34` only checks `refs/remotes/$1/HEAD`, printing `fatal:` noise to stderr in clones initialized with `git remote add` that lack a remote `HEAD` symref even when `refs/remotes/$1/main` exists.
- **`quest.toml` CI trigger ([PR #36](https://github.com/kixel-ai/rind-patch/pull/36))**: Adding 2-line `quest.toml` triggered a full post-merge Rust `Build` on `main` because `quest.toml` was missing from `.github/workflows/build.yml`'s `paths-ignore`.

Implementation steps:
1. In `.githooks/pre-push`:
   - Update the header comment on line 2 to note that no-op (`Everything up-to-date`), docs, quest, `quest.toml`, and agent-skill-only pushes skip `just ci`.
   - In `check_paths`, mirror root-only `quest.toml` alongside `LICENSE-*` (`LICENSE-*|quest.toml` after the `*/*) return 1 ;;` guard).
   - In `docs_only`, require Git's two arguments (`[ "$#" -eq 2 ] && [ -n "$1" ] && [ -n "$2" ] || return 1`) so manual 0-arg invocations still fail safe and run `just ci`.
   - Keep the existing single `while` loop, changing it to `while IFS=' 	' read -r local_ref local_sha remote_ref remote_sha extra || [ -n "${local_ref-}" ]; do`, and remove `seen=false` / `seen=true` / `[ "$seen" = true ]`. Truly empty 0-byte stdin exits the loop and returns `0` (skipping `just ci` for 0 pushed refs), while blank lines (`\n`) and non-newline-terminated malformed input (`"garbage"`) enter the loop and fail the existing 4-field validation (`return 1`).
   - Keep existing 4-field validation (`[ -n "$local_ref" ] && [ -n "$local_sha" ] && [ -n "$remote_ref" ] && [ -n "$remote_sha" ] && [ -z "$extra" ] || return 1`), `40|64` SHA length check, all-zeros deletion skip, `--no-renames` diff, and root-only allowlist checks in `check_paths`.
   - Resolve `base` with `base=$(git merge-base "$local_sha" "refs/remotes/$1/HEAD" 2>/dev/null) || base=$(git merge-base "$local_sha" "refs/remotes/$1/main" 2>/dev/null) || return 1`.
2. In `.github/workflows/build.yml`:
   - Add `'quest.toml'` under `on.push.paths-ignore`.
3. Validation:
   - Run `shellcheck .githooks/pre-push` and `actionlint .github/workflows/build.yml`.
   - Test `.githooks/pre-push` in a temporary scratch repo under `.tmp/` (cleaned up afterward) covering:
     - 0-byte stdin with 2 args (`Everything up-to-date` no-op push) → exits 0 without running `just ci`.
     - 0-arg manual invocation with empty stdin → runs `just ci`.
     - Blank line (`\n`) and non-newline-terminated garbage (`"garbage"`) → both run `just ci`.
     - Root `quest.toml` change → exits 0; nested `foo/quest.toml` → runs `just ci`.
     - Docs-only push in a clone without `refs/remotes/origin/HEAD` but with `refs/remotes/origin/main` → exits 0 without running `just ci` or stderr noise.
     - Earlier-code-then-docs push, code-to-docs rename, and direct code push → all run `just ci`.
     - Branch deletion ref tuple (`40` zeros) → exits 0 without running `just ci`.
   - Record [PR #32](https://github.com/kixel-ai/rind-patch/pull/32) via `quest pr caused-by` (`severity medium`, found by person/check — broke `pull_request_create` on already-pushed branches).

## Related

- [Retire .githooks/pre-push once the kixel.quest merge queue is live](/quest/m0/retire-pre-push-hook.md) - deletes `.githooks/pre-push` once `Queue / Check` is live
- [Add mechanical shim, workspace, feature-forwarding, and target gates to sh/check.sh](/quest/m0/mechanical-shim-and-target-gates.md) - owns the `x86_64-unknown-none` and `aarch64-unknown-none` `no_std` checks in `sh/check.sh`
