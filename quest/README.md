# rind-patch questline

## Goal

Keep `rind-patch`'s `[patch.crates-io]` shims (`ring` and `aws-lc-rs`) drop-in compatible, verified across targets and major downstream crates, and ready for first-try adoption by engineers and coding agents.

## Plan

`m0` holds urgent shim correctness bugs and CI blind spots that break real workspaces today (`no_std`, MSRV, minimum adapter pins, feature guards, and downstream consumer verification). `m1` holds cold-start onboarding documentation (`README.md` swap guide, examples, `llms.txt`), automated upstream drift monitoring, and post-release pin bumps blocked on upstream `kixel-ai/rind` releases.

`rind-patch` is now in low-touch maintenance mode: avoid proactive refactoring or hardening quests, and open new quests only for upstream `ring` / `aws-lc-rs` features or breaking series, required adapter pin or MSRV bumps, or verified shim bugs. Keep `sh/drift.sh`'s lockstep adapter-release alerts and `rev = "<commit>"` pinning without git tags.
