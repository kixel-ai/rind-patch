# rind-patch questline

## Goal

Keep `rind-patch`'s `[patch.crates-io]` shims (`ring` and `aws-lc-rs`) drop-in compatible, verified across targets and major downstream crates, and ready for first-try adoption by engineers and coding agents.

## Plan

`m0` holds the one-time finish line for correctness and CI: now that `kixel.quest`'s merge queue (`Queue / Check`) is live on `main`, a single final `m0` cleanup PR retires `.githooks/pre-push` and `.github/workflows/build.yml`, fixes `drift.yml`'s `rust-toolchain.toml` override, and unifies `actionlint` + remaining invariant polish in `sh/check.sh`. `m1` holds post-release lockstep adapter pin bumps blocked on upstream `kixel-ai/rind` releases.

Once that final `m0` cleanup lands, keep `rind-patch` in quiet maintenance mode (`VISION.md`): stop opening proactive hardening, refactoring, or ecosystem-matrix quests, and edit `main` only for lockstep `rind-*` adapter bumps, upstream `ring`/`aws-lc-rs` features or breaking series, or reproduced swap bugs. Keep `sh/drift.sh`'s lockstep adapter-release alerts and `rev = "<commit>"` pinning without git tags.

Decided 2026-12-29 (Maintainer, `/quest-plan`): dropped `quest/m1/scheduled-ecosystem-swap-matrix.md` (reversing PR #37's scheduled ecosystem matrix bet, aligned with `kixel-ai/rind#3032`) and trimmed `sh/drift.sh` upgrades to daily cron + `yanked_pin` + `stale_features` without an offline synthetic JSONL test harness (re-affirming PR #24).

Decided 2026-12-30 (Maintainer, `/quest-plan`): retire `.github/workflows/build.yml` alongside `.githooks/pre-push` (trimming `alert.yml` to `[Drift]`) now that `Queue / Check` is live on `main`, and fold the `drift.yml` / `sh/check.sh` follow-ups into `quest/m0/retire-pre-push-hook.md` so `main` takes one final `m0` cleanup PR instead of extra churn.
