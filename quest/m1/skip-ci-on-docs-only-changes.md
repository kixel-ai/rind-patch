# [XS] Skip Rust CI on docs-only changes

## Goal

Docs, quest, and agent-skill changes (`*.md`, `llms.txt`, `LICENSE-*`, `quest/**`, `.agents/**`, `.claude/**`) skip the full 386-invocation Rust build in both `.github/workflows/build.yml` and `.githooks/pre-push`, eliminating ~850 MB of local `target/` disk allocation and ~93 s of uncached GitHub Actions runner time on documentation and quest PRs without weakening pre-merge checks on code changes.

Non-goals: refactoring `sh/check.sh`, adding `Swatinem/rust-cache` to `build.yml`, deleting `target/` inside `.githooks/pre-push` (worktree teardown owns artifact cleanup), or changing `quest/README.md`'s low-touch maintenance-mode rule beyond this single exception.

## Plan

Measured baseline (PR #28 / commit `290c2e1`, which modified only `README.md`, `VISION.md`, and `llms.txt`):
- `.githooks/pre-push` ran full `just ci` locally, creating an **849 MB** `target/` directory in a fresh worktree (`t3-6a850435`) for a 284 KB repository (~3,000× disk blowup).
- Merging PR #28 triggered an uncached **93 s** `Build` workflow on `ubuntu-24.04` (run `52417056476`).

Settled decisions:
- ✅ Always compute the pushed branch's changed files against `git merge-base "$local_sha" "refs/remotes/$1/HEAD"` rather than against `$remote_sha` (even when updating an existing branch, comparing only `$remote_sha..$local_sha` would let earlier unchecked code pushed via `--no-verify`, a web edit, or an unhooked clone slip past a subsequent docs-only push when PRs run no CI).
- ✅ Do not clean `target/` inside `.githooks/pre-push` (agents following `AGENTS.md` run `just ci` before pushing so `target/` already exists, and deleting `target/` after every push would force cold rebuilds on multi-round review pushes; leave `target/` cleanup to worktree retirement).

Implementation steps (once the `## Waiting` maintainer choice is settled):
1. In `.github/workflows/build.yml`:
   - Add `paths-ignore` under `on.push` for non-code paths: `**.md`, `llms.txt`, `LICENSE-*`, `quest/**`, `.agents/**`, `.claude/**`.
   - Update the comment on lines 6–7 to note that docs/quest-only pushes skip `just ci`.
2. In `.githooks/pre-push` (or delete `.githooks/pre-push` instead if the maintainer picks the merge-queue option):
   - Read pushed ref tuples (`local_ref local_sha remote_ref remote_sha`) from stdin.
   - Skip `just ci` only when every pushed ref is either a branch deletion (`local_sha` is all zeros) or `git diff --name-only "$base..$local_sha"` — where `base=$(git merge-base "$local_sha" "refs/remotes/$1/HEAD")` — contains **only** paths matching the docs/quest/skill allowlist (`*.md`, `llms.txt`, `LICENSE-*`, `quest/*`, `.agents/*`, `.claude/*`).
   - Fail safe: if stdin is empty, `base` cannot be resolved locally, or any changed path falls outside the allowlist, run `just ci`.
3. In `AGENTS.md:5`, update the pre-push description to mention that docs/quest-only pushes skip `just ci` (or remove the hook mention if `.githooks/pre-push` was deleted).
4. Verify `.githooks/pre-push` with a synthetic docs-only ref tuple (exits 0 without running `just ci`), a deletion ref tuple (exits 0), a branch containing an earlier code commit followed by a docs commit (runs `just ci`), and a direct code-change tuple (runs `just ci`). Validate `.github/workflows/build.yml` syntax and run `just ci`.

## Waiting

- Maintainer: Allow a one-off exception to `quest/README.md`'s maintenance-mode freeze to skip Rust CI on docs/quest-only changes, or retire `.githooks/pre-push` if the `kixel.quest` merge queue is already live?
  - Allow docs-only CI skip (Recommended) - docs and quest PRs (`#23`–`#25`, `#28`) are the main maintenance-mode traffic and currently burn ~850 MB local disk + ~93 s GitHub Actions per push/merge
  - Delete `.githooks/pre-push` and add `paths-ignore` to `build.yml` only - choose this if `kixel.quest`'s merge queue is already live on `kixel-ai/rind-patch`
  - Drop this quest - keep `quest/README.md`'s maintenance-mode freeze strict with zero workflow or hook edits
