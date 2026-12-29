# rind-patch questline

## Goal

Keep `rind-patch`'s `[patch.crates-io]` shims (`ring` and `aws-lc-rs`) drop-in compatible, verified across targets and major downstream crates, and ready for first-try adoption by engineers and coding agents.

## Plan

`m0` holds shim correctness bugs, pre-merge CI / merge-queue gating, and mechanical verification gates (`no_std`, `wasm32`, feature edges, workspace/naming invariants, single-`rind` resolution, and downstream consumer verification). `m1` holds onboarding docs, daily upstream drift detection with offline regression tests, scheduled real-world ecosystem swap verification, and post-release pin bumps blocked on upstream `kixel-ai/rind` releases.

Keep the shims themselves zero-logic re-exports (`VISION.md`) and reject verification theater, while investing aggressively in mechanical checks, pre-merge blast-radius protection, and pruning dead hooks or workarounds. Keep `sh/drift.sh`'s lockstep adapter-release alerts and `rev = "<commit>"` pinning without git tags.
