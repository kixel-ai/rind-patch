# [XS] Retire .githooks/pre-push once the kixel.quest merge queue is live

## Goal

Delete `.githooks/pre-push` (per its own retirement comment) and remove all references to it in `AGENTS.md`, `.github/workflows/build.yml`, and `sh/check.sh` once `kixel.quest`'s merge queue (`Queue / Check`) is enforced on `main` via [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038).

Non-goals: modifying `.github/workflows/queue.yml` / `queue-build.yml` or relaxing `sh/check.sh`.

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Delete `.githooks/pre-push` once the `kixel.quest` merge queue enforces `Queue / Check` on `main`, eliminating duplicated path-filter logic and hook maintenance (rejected: keeping `.githooks/pre-push` alongside an active merge queue).

Implementation steps:
1. Verify `Queue / Check` is live and required on `main`'s GitHub ruleset.
2. Delete `.githooks/pre-push`.
3. Update `AGENTS.md` to state that `Queue / Check` gates `main` pre-merge through `kixel.quest`'s merge queue (removing the `.githooks/pre-push` sentence).
4. Update `.github/workflows/build.yml`'s header comment (lines 6–7) to remove the `.githooks/pre-push` mention, and remove any `.githooks/pre-push` target from `sh/check.sh`'s `shellcheck` invocation if present.
5. Validation: run `just ci`, `actionlint .github/workflows/*.yml`, and `quest check`, and verify `rg -n 'pre-push'` leaves no stale references in active docs or scripts.

## Required

- [Add kixel.quest merge-queue workflows and minimal flake.nix](/quest/m0/add-merge-queue-workflows-and-flake.md) - provides `queue.yml` and `queue-build.yml` on `main`

## Waiting

- kixel-ai/dotfiles: [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038) (register `kixel-ai/rind-patch` in `quest-land.toml`, admit `rind-patch/.github/workflows/queue-build.yml@refs/heads/main` on `public-linux-arm64`, and run `repo-settings apply`) — wait until `gh api repos/kixel-ai/rind-patch/rules/branches/main --jq '.[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context'` reports `Queue / Check` on `main` and a candidate push to `quest-queue/main/candidate` succeeds.

## Related

- [Fix pre-push on no-op pushes and check no_std default features](/quest/m0/fix-pre-push-noop-and-nostd-default-check.md) - interim hook fix superseded once `.githooks/pre-push` is deleted
