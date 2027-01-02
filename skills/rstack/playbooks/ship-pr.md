# Ship PR Playbook (Shift-Left & Lander Merge Gate)

Use for every delegated or non-trivial PR before Push #1 through Lander merge.

## 1. Shift Left Before Push #1 (`Executor` / `Perf Demon`)

- **Confirm claim & slice first:** ensure the issue is claimed and non-overlapping (`Backlog` / `--overlap`), and non-trivial specs are formalized (`Formalizer`) before spawning a builder.
- **Launch CLI builders via `scripts/spawn-codex.sh --role executor|perf-demon`:** enforces worktree isolation, overlap checks, PR-slot caps, bounded RAM, and `worker.md` boundaries. For `decision-log` sprints, capture `origin/main` Before evidence first and pass `--decision-log "$RUN_DIR/decisions-<worker>.md"`.
- **Stateful & cache/FS shift-left before Push #1:** pass `--stateful` for state machines, async lifecycles, caches, or concurrency coordinators (require a seeded property test or formal model). For every filesystem or cache PR, verify all 5 recurring failure classes locally before handoff:
  1. **Settled-stamp tests:** backdate mtimes past the racy window and advance clock; assert both `0` re-reads on settled hit and real invalidation on mutation.
  2. **Symlinks & path boundaries:** verify retargeted symlinks, dangling symlinks (target created later), pnpm/intermediate `node_modules/` dirs, and trailing-slash directory-only specifiers cannot serve stale hits.
  3. **In-flight coalescing:** scope coalescing so concurrent mutations cannot observe stale pre-edit walks or bytes.
  4. **Error fidelity:** never swallow non-`ENOENT` errors (`EACCES`, `EISDIR`, `EMFILE`) into silent missing/fallback paths.
  5. **Truncated/capped scans:** invalidate on additions and deletions when a scan hit `MAX_SOURCE_FILES` or an entry cap.
- **Diff-scoped fault check:** invert or remove each new guard, confirm the new test goes red, then restore.
- **Single-pass local checks:** builders run targeted bounded tests + changed-file lint/format only; auditors inspect diffs without rerunning passing tests; the push gate (`pr-pusher`) runs the repo's changed-file check script once right before push. Full workspace and E2E suites run in CI.

## 2. Blinded Review & Push-Before-Proof Ordering (1 to 2 Rounds Max)

- **Blinded cross-family review, inspection-only:** run a fast single-pass pre-push audit with a different model family from the builder, stripping builder/model identity and self-summary prose. Pass only the spec, exact-SHA diff, and verification output; audit invariants and the 5-item Cache/FS checklist by inspection without rerunning passing tests or full typechecks.
- **Opt-in dual-builder competition (forks only):** for genuine architectural or concurrency forks, run 2 isolated builders and hand anonymized diffs to a blinded judge.
- **Block only on live repros or concrete invariants:** keep speculative risks non-blocking; cap at 2 rounds (if round 2 hits another state/lifecycle bug, extend the seeded property test to catch the whole class locally).
- **Judge bot comments on merit:** fix real findings cleanly (preferring deletions over relaxing budgets) and reply with commit SHA + measured result.
- **Push and review before real-app proof:** never run heavy real-app proofs before push or before automated/bot reviews pass. Run ONE exact-HEAD proof strictly after push and review approval so HEAD changes never burn duplicate receipts.

## 3. Lander Fail-Closed Merge Gate (Sole Writer to `main`)

`pr-pusher` may own push gating, PR creation, and review tracking without touching `main`; **only Lander** (`RSTACK_LANDER_SLOTS=1`) merges to `main`. Land only when every box holds on the exact pushed HEAD:
- `main` is green and Lander read the product diff personally.
- All required CI checks pass (fail closed if product code changed with `0` tests executed) and independent reviews approve with `0` unresolved threads.
- Exact-SHA real-app verification (and before/after UI evidence when required) is attached on the exact pushed HEAD with zero leaked processes or locks.
- Merge output explicitly confirms merge before retiring the worker, pruning the worktree, closing the issue, or marking `decision-log` `shipped`. Fast-forward primary checkout `main` immediately.
- **Two-tier verification:** keep pre-merge receipts fast and isolated; verify auth, packaging, or real-hardware paths post-merge with clean revert readiness.
