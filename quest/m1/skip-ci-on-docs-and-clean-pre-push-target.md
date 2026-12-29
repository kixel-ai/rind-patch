# [XS] Skip Rust CI on docs-only changes and clean fresh pre-push target dirs

## Goal

Docs, quest, and agent-skill changes (`*.md`, `llms.txt`, `LICENSE-*`, `quest/**`, `.agents/**`, `.claude/**`) skip the full 386-invocation Rust build in both `.github/workflows/build.yml` and `.githooks/pre-push`, and `.githooks/pre-push` does not leave ~850 MB of orphaned `target/` artifacts behind in fresh agent worktrees after `git push`.

Non-goals: deleting `.githooks/pre-push` before `kixel.quest`'s merge queue is confirmed live on `kixel-ai/rind-patch`, adding `Swatinem/rust-cache` to `build.yml`, or changing `sh/check.sh` internals (handled in [cut-check-script-recompiles-and-index-locks](/quest/m1/cut-check-script-recompiles-and-index-locks.md)).

## Plan

Measured baseline (PR #28 / commit `290c2e1`, which modified only `README.md`, `VISION.md`, and `llms.txt`):
- `.githooks/pre-push` ran full `just ci` locally, creating an **849 MB** `target/` directory in a fresh worktree (`t3-6a850435`) for a 284 KB repository (~3,000× disk blowup).
- Merging PR #28 triggered an uncached **93 s** `Build` workflow on `ubuntu-24.04` (run `52417056476`).

Settled decisions:
- ✅ Keep `.githooks/pre-push` active with a docs-only fast-path and fresh-worktree target cleanup rather than deleting it now (recent PRs `#23`–`#29` were merged manually rather than by a queue bot, and PRs run no GitHub Actions CI, so deleting the hook prematurely would drop pre-merge verification for code changes; keep the existing header comment to delete the hook once the queue is live).
- ✅ When `CARGO_TARGET_DIR` is unset and `$PWD/target` does not already exist before `.githooks/pre-push` invokes `just ci`, remove `$PWD/target` on exit via `trap` instead of sharing one global `CARGO_TARGET_DIR` across worktrees (a shared target dir serializes concurrent agents on Cargo's `.cargo-lock`, whereas cleaning an auto-created `$PWD/target` leaves fresh agent worktrees at 284 KB with zero lock contention while preserving warm `$PWD/target` directories in persistent developer checkouts and remaining compatible with `mbx` external caching).

Implementation steps:
1. In `.github/workflows/build.yml`, add `paths-ignore` under `on.push` for non-code paths:
   - `**.md`
   - `llms.txt`
   - `LICENSE-*`
   - `quest/**`
   - `.agents/**`
   - `.claude/**`
2. In `.githooks/pre-push`:
   - Read pushed ref tuples (`local_ref local_sha remote_ref remote_sha`) from stdin.
   - Skip `just ci` when every pushed ref is either a branch deletion (`local_sha` is all zeros) or its diff against `remote_sha` (or, for a new branch with all-zero `remote_sha`, `git merge-base "$local_sha" "refs/remotes/$1/HEAD"`) contains **only** paths matching the same docs/quest/skill allowlist (`*.md`, `llms.txt`, `LICENSE-*`, `quest/*`, `.agents/*`, `.claude/*`).
   - Fail safe: if stdin is empty, a base commit cannot be resolved locally, or any changed path falls outside the allowlist, run `just ci`.
   - Before running `just ci`, if `CARGO_TARGET_DIR` is unset and `target/` does not already exist in the checkout root, register an `EXIT` trap that removes `target/` after `just ci` finishes (instead of `exec`, so the trap runs and preserves `just ci`'s exit code).
3. Verify:
   - Test `.githooks/pre-push` against a synthetic docs-only ref tuple (exits 0 without running `just ci`), a deletion ref tuple (exits 0), and a Rust/TOML ref tuple (runs `just ci` and cleans up a newly created `target/` while preserving a pre-existing `target/`).
   - Validate `.github/workflows/build.yml` syntax and run `just ci`.

## Related

- [Eliminate duplicate compilations and repeated index locks in sh/check.sh](/quest/m1/cut-check-script-recompiles-and-index-locks.md) - complementary `sh/check.sh` CPU/disk/lock-contention reductions on a disjoint file surface
