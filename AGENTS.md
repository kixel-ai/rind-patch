`rind-patch` holds unpublished `[patch.crates-io]` shim crates (`ring/`, `aws-lc-rs/`) re-exporting [kixel-ai/rind](https://github.com/kixel-ai/rind)'s published adapters (`rind-ring`, `rind-aws-lc-rs`).

- Upstream: `kixel-ai/rind` (`sh/patch.sh` and `patch/fixture` test these shims against local adapters).
- Keep the root `[workspace]` restricted to published-name shims; keep any test fixtures or examples in their own excluded `[workspace]` so downstream `[patch.crates-io]` consumers never resolve fixture dependencies.
- Pull requests run no CI. Run `just ci` locally before pushing code. `.githooks/pre-push` enforces it and skips docs, quest, and agent skill changes alone. Both `just ci` and `.github/workflows/build.yml` run `sh/check.sh`, whose header lists the required tools and Rust targets. Add checks there.
- `just drift` compares the shims with the latest crates.io releases; `.github/workflows/drift.yml` runs it weekly.
- Quests: before any work, run `quest context` and follow it, or read https://github.com/kixel-ai/quest/blob/main/docs/context.md where `quest` is not installed, unless this session already holds its rules.
