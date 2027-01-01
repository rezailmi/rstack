# Ship PR Playbook (Shift-Left & Lander Merge Gate)

Use for every delegated or non-trivial PR before Push #1 through Lander merge.

## 1. Shift Left Before Push #1 (`Executor` / `Perf Demon`)

- **Confirm claim & slice first:** ensure the issue is claimed and non-overlapping (`Backlog` / `--overlap`), and non-trivial specs are formalized (`Formalizer`) before spawning a builder.
- **Launch CLI builders through `scripts/spawn-codex.sh --role executor` (or `--role perf-demon`):** it enforces git worktree isolation, file-overlap checks, fail-closed PR-slot caps, bounded worker RAM, `worker.md` role boundaries, and the Shift-Left Pre-Push Gate. When a `decision-log` run is active (multi-PR sprint, UI/taste fork, or morning handoff), capture `origin/main` Before evidence first and pass `--decision-log "$RUN_DIR/decisions-<worker>.md"`.
- **Stateful PRs require a model before Push #1:** pass `--stateful` for state machines, async lifecycles, caches, or concurrency coordinators. Require a seeded property test (`fast-check` / `proptest` / `hypothesis`), or a formal model for cross-process races, before `[ready-to-push]`.
- **Diff-scoped fault check (or mutation test):** invert or remove each new guard, confirm the new test goes red, then restore (or run diff-scoped `Stryker` / `cargo-mutants` on critical invariants).
- **Fast local, heavy CI:** run only changed-scoped local checks (the repo's changed-file lint/typecheck script, nearest tests, bundle/size budgets). For compiled monorepos like Rust, lint/test only the changed crate locally (`cargo clippy -p <crate> --all-targets -- -D warnings` under `sccache`). Leave full workspace, integration, and E2E suites to CI unless reproducing a CI-only failure or risky migration.

## 2. Split Build and Blinded Review (1 to 2 Rounds Max)

- **Blinded cross-family review, no self-review:** review with a different model family from the builder (e.g. Gemini/Claude reviewing Codex, or Codex reviewing Claude/Gemini). Strip builder/model identity and self-summary prose before review; pass only the spec, exact-SHA diff, and verification output. Reviewers run only targeted repros and never re-run passing full suites on that SHA.
- **Opt-in dual-builder competition (forks only):** for genuine architectural forks or tricky concurrency/perf designs, run 2 isolated builders that cannot see each other and hand both anonymized diffs to a blinded cross-family judge. Never use dual builders on routine fixes.
- **Block only on live repros or concrete invariants:** speculative risks without a repro or broken invariant stay non-blocking follow-ups.
- **Hard 2-round cap:** if a PR hits round 2 on a state or lifecycle bug, stop point-patching. Extend the seeded state-machine property test to surface every remaining interleaving locally, fix the whole class in one commit, and push once.
- **Judge bot comments on merit:** fix real findings cleanly (preferring deletions/trims over relaxing budgets) and reply with exact commit SHA + measured result before resolving the thread.

## 3. Lander Fail-Closed Merge Gate (Sole Writer to `main`)

**Only Lander writes or merges to `main`** (serialized via `RSTACK_LANDER_SLOTS=1`). Builders and Researcher-wing workers never merge. Land only when every box holds on the exact pushed HEAD:
- `main` is green and Lander / Engineering Manager read the entire product diff personally.
- All required CI checks pass (fail closed if product code changed with `0` tests executed) and independent review approves with `0` unresolved threads.
- For user-facing or UI changes, exact-SHA real-app verification and before/after visual evidence are recorded per the repository's `AGENTS.md` / overlay, with zero leaked test processes or temp locks.
- The merge command explicitly confirms the PR is merged before retiring the worker, pruning the worktree, closing the issue, or setting a `decision-log` change status to `shipped`. Fast-forward primary checkout `main` immediately after merge.
- **Two-tier verification:** keep pre-merge receipts fast and isolated (mocking external services where needed), and verify auth, packaging, or real-hardware paths post-merge on a live/packaged build with clean revert readiness if live smoke fails.
