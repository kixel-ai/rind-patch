# rind-patch questline

## Goal

Keep `rind-patch`'s `[patch.crates-io]` shims (`ring` and `aws-lc-rs`) drop-in compatible, verified across targets and major downstream crates, and ready for first-try adoption by engineers and coding agents.

## Plan

`m0` holds the one-time finish line for correctness and CI: the interim `.githooks/pre-push` no-op fix, `kixel.quest` merge-queue gating (`flake.nix` + `queue.yml`/`queue-build.yml`) and subsequent hook retirement, and fast mechanical verification gates (`no_std`, `wasm32`, static feature forwarding, workspace/naming invariants, single-`rind` resolution, and transitive `fips` refusal). `m1` holds the small daily drift upgrade (yanked pins + stale features) and post-release lockstep adapter pin bumps blocked on upstream `kixel-ai/rind` releases.

Once `m0` and the `m1` drift tweak land, keep `rind-patch` in quiet maintenance mode (`VISION.md`): stop opening proactive hardening, refactoring, or ecosystem-matrix quests, and edit `main` only for lockstep `rind-*` adapter bumps, upstream `ring`/`aws-lc-rs` features or breaking series, or reproduced swap bugs. Keep `sh/drift.sh`'s lockstep adapter-release alerts and `rev = "<commit>"` pinning without git tags.
