# [S] Add kixel.quest merge-queue workflows and minimal flake.nix

## Goal

Gate `main` pre-merge through `kixel.quest`'s merge queue on `[self-hosted, public-linux-arm64]` (matching `kixel-ai/quest`, `rind`, `swole`, `crabx`, and `klaw`) so unverified commits cannot land on `main` and break unpinned consumers or `kixel-ai/rind`'s nightly `sh/patch.sh`:

- Add minimal `flake.nix`, `flake.lock`, and `rust-toolchain.toml` providing the exact toolchain, Rust targets (`x86_64-unknown-none`, `aarch64-unknown-none`, `wasm32-unknown-unknown`, `wasm32-wasip2`), and tools (`jq`, `just`, `shellcheck`, `actionlint`) so both `public-linux-arm64` merge-queue runners and local `nix develop --command just ci` work without borrowing another repo's dev shell.
- Add `.github/workflows/queue.yml` (`push` to `quest-queue/main/candidate`, calling `kixel-ai/rind-patch/.github/workflows/queue-build.yml@main`) and `.github/workflows/queue-build.yml` (`workflow_call`, job name `Check` reporting `Queue / Check`, running on `[self-hosted, public-linux-arm64]` via `kixel-ai/quest/.github/actions/queue-run`).
- Add `quest.toml` to `.github/workflows/build.yml`'s `paths-ignore` so `quest.toml`-only changes no longer trigger full Rust CI runs (as happened in PR #36).

Non-goals: editing `kixel-ai/dotfiles` here (tracked cross-repo in [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038)), deleting `.githooks/pre-push` before the ruleset is active (tracked in `/quest/m0/retire-pre-push-hook.md`), or adding `flake.nix` heavy dependencies beyond what `just ci`, `quest check`, and workflow lints need.

## Plan

Decided 2026-12-29 (Maintainer, `/quest-plan`):
- ✅ Use `.github/workflows/queue.yml` + `.github/workflows/queue-build.yml` on `[self-hosted, public-linux-arm64]` with a minimal `flake.nix` + `rust-toolchain.toml` (matching `kixel-ai/swole` / `crabx` / `quest`), and track `dotfiles` registration + runner-group admission in [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038) (rejected: GitHub-hosted `ubuntu-24.04` merge gate, which `dotfiles` `repo_settings.py` forbids on public `OWN_QUEUE` gates; skipping the merge queue and relying solely on opt-in `.githooks/pre-push`).

Implementation steps:
1. Add `rust-toolchain.toml` pinning `channel = "stable"` with components `["clippy", "rustfmt"]` and targets `["x86_64-unknown-none", "aarch64-unknown-none", "wasm32-unknown-unknown", "wasm32-wasip2"]`.
2. Add a minimal `flake.nix` (modeled on `kixel-ai/swole`, using `quest.lib.mkFlake` with `nixpkgs.follows = "quest/nixpkgs"` and the `nix.kixel.quest` substituter) exposing a default devShell with the `rust-toolchain.toml` toolchain, `jq`, `just`, `shellcheck`, and `actionlint`. Generate `flake.lock` with `nix flake lock`.
3. Add `.github/workflows/queue.yml`:
   - Trigger on `push: branches: [quest-queue/main/candidate]`.
   - `permissions: contents: read` (plus `pull-requests: read` if `check-picks: "true"` is enabled on `queue-run`).
   - Single job `build` with `name: Queue` calling `uses: kixel-ai/rind-patch/.github/workflows/queue-build.yml@main` (matching `kixel-ai/swole`/`crabx`).
4. Add `.github/workflows/queue-build.yml`:
   - `on: workflow_call:`, `permissions: contents: read` (and `pull-requests: read` for `check-picks`).
   - Job `check` with `name: Check` so the reported status context is `Queue / Check` (matching [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038)).
   - Guard `if:` strictly matching `github.repository == 'kixel-ai/rind-patch' && github.event_name == 'push' && !github.event.deleted && github.ref_protected && github.ref == 'refs/heads/quest-queue/main/candidate'`.
   - `runs-on: [self-hosted, public-linux-arm64]`, `timeout-minutes: 30`, `env: CARGO_INCREMENTAL: 0`.
   - Use `kixel-ai/quest/.github/actions/queue-run` pinned to the latest release commit SHA with `check-picks: "true"` and a command running `nix develop --command bash -euo pipefail -c ...` that checks `git diff --no-renames --name-only "$BASE..HEAD"`: if every changed path matches the docs/quest/skill/`quest.toml` allowlist, run `quest check` and exit 0 (keeping `Queue / Check` green and fast on docs-only candidates without `paths-ignore` stalling the required check); otherwise run `actionlint` and `just ci`.
5. In `.github/workflows/build.yml` and `.githooks/pre-push`:
   - Add `'quest.toml'` to `.github/workflows/build.yml`'s `on.push.paths-ignore` (keeping `build.yml` as post-merge `main` coverage on `ubuntu-24.04` x86_64 alongside `public-linux-arm64` merge-queue gating).
   - Mirror root-only `quest.toml` in `.githooks/pre-push`'s `check_paths` allowlist (`LICENSE-*|quest.toml`) so local pushes match `paths-ignore` until `/quest/m0/retire-pre-push-hook.md` deletes the hook.
6. Validation:
   - Run `actionlint .github/workflows/*.yml`.
   - Run `nix flake check` (or `nix develop --command just ci` inside `quest gate`) to verify the devShell builds cleanly and runs `just ci` without `~/work/rind`.
   - Verify `git ls-files` and `du -sh` confirm clone overhead remains tiny (a few KB for `flake.nix`, `flake.lock`, `rust-toolchain.toml`, and workflow YAML).

## Related

- [Retire .githooks/pre-push once the kixel.quest merge queue is live](/quest/m0/retire-pre-push-hook.md) - follow-up deletion once [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038) activates the ruleset
- [Fix pre-push on no-op pushes and check no_std default features](/quest/m0/fix-pre-push-noop-and-nostd-default-check.md) - short-term pre-push unblock until the merge queue is live
- [Add mechanical shim, workspace, feature-forwarding, and target gates to sh/check.sh](/quest/m0/mechanical-shim-and-target-gates.md) - runs inside `Queue / Check` via `just ci`
- [kixel-ai/dotfiles#2038](https://github.com/kixel-ai/dotfiles/issues/2038) - cross-repo registration in `quest-land.toml` and `public-linux-arm64` runner-group admission
