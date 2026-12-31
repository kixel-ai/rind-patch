# rind-patch questline

## Goal

Keep `rind-patch`'s `[patch.crates-io]` shims (`ring` and `aws-lc-rs`) drop-in compatible, verified across targets and major downstream crates, and ready for first-try adoption by engineers and coding agents.

## Plan

`m0` (correctness, mechanical gates, and `kixel.quest` merge queue) is complete as of PR #45, which retired `.githooks/pre-push` and `.github/workflows/build.yml`. `m1` holds post-release lockstep adapter pin bumps blocked on upstream `kixel-ai/rind` releases.

`rind-patch` is now in quiet maintenance mode (`VISION.md`): stop opening proactive hardening, refactoring, or ecosystem-matrix quests, and edit `main` only for lockstep `rind-*` adapter bumps, upstream `ring`/`aws-lc-rs` features or breaking series, or reproduced swap bugs. Keep `sh/drift.sh`'s lockstep adapter-release alerts and `rev = "<commit>"` pinning without git tags.

Decided 2026-12-29 (Maintainer, `/quest-plan`): dropped `quest/m1/scheduled-ecosystem-swap-matrix.md` (reversing PR #37's scheduled ecosystem matrix bet, aligned with `kixel-ai/rind#3032`) and trimmed `sh/drift.sh` upgrades to daily cron + `yanked_pin` + `stale_features` without an offline synthetic JSONL test harness (re-affirming PR #24).

Decided 2026-12-31 (Orchestrator, `/quest-plan`): after a read-only bug hunt of `main` (`ab0fe80`), opened no new quest and removed the empty `quest/m0/` milestone. Folded linking `examples/wasm-browser` (`cargo build`) into `quest/m1/bump-rind-aws-lc-rs-1-20.md` so the `wasm32-unknown-unknown` `cdylib` is generated and linked when `rind 0.6.0` lands, and dropped unreproduced harness/script polish items (`https_request` `close_notify` buffering, `tls()` `read_tls` drain loop, `sh/check.sh` symlink/`all(.packages[])`/`fips-smoke` ordering/sorting/wording) under quiet maintenance mode to avoid extra `main` commits churning unpinned downstream `Cargo.lock`s.
