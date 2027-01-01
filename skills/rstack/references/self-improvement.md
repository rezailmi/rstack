# Closed-Loop Self-Improvement (System + CI/CD + Skills)

Load this reference when running `system-looper` or `cicd-looper` rounds, auditing prose rules into checks, isolating a red `main`, tracking PR outcomes, or evolving orchestration skills.

## 1. Measure Before Optimizing

Pull concrete minutes, percentiles, reruns, and cgroup/memory peaks from CI and system logs every sprint or hour, even when everything looks green. Never optimize by intuition.

## 2. Isolate Red `main` with `O(log N)` Bisect

When `main` turns red after a burst of merges and a single rerun rules out a flake:
1. Freeze non-fix merges.
2. Run `git bisect start HEAD <last-green-sha>` with a fail-closed check script (`git bisect run ...`) to isolate the exact culprit commit in `O(log N)` steps.
3. Forward-fix first (or revert only if forward-fix exceeds 15 minutes); add a regression guard before unfreezing merges.

## 3. Prose-to-Check Distillation (Enforce & Delete)

A rule in a prompt gets forgotten; a rule in a type, lint, or test does not. Periodically run an Enforce & Delete audit across `AGENTS.md` and skill files:
1. List every enforceable rule in prose.
2. Move each one into a fast linter (`oxlint` / `clippy` / custom lint), type constraint, or test.
3. **Delete the prose sentence** once enforced.
4. Plant 5 deliberate bugs violating those rules and verify the checks catch all 5, then revert the planted bugs.

## 4. Eliminate the #1 Measured Bottleneck in Structure

Move repeated operational failures into scripts, lints, types, or tests:
- **Deflake recurring flakes** at the source instead of rerunning.
- **Add `< 50ms` fail-closed guards** at push or merge time for repeated failure classes (atomic write + unit check + env kill switch).
- **Zero-work CI guards:** fail closed when product files changed with `0` executed tests.
- **Backpressure & dual-lane scheduling:** gate concurrent heavy/compiled builds (`RSTACK_RUST_SLOTS=1`, `<= 2` heavy PRs of 4 slots) and memory headroom (`min(MemAvailable, cgroup headroom) >= RSTACK_MIN_FREE_MIB`) so workers never thrash shared runners or OOM.
- **Kill gates that fail empirical checks:** remove any pre-push gate that increases critical-path latency or false-stop rate.

## 5. End-of-Day Friction Retro & Blinded A/B Skill Evals

- Log per-PR outcome rows (`pr`, `lines`, `pushes`, `review_rounds`, `ci_min`, `first_push_clean`) in `$SCRATCH/pr-outcomes.tsv` during multi-PR sprints to spot friction objectively.
- At the end of a sprint or day, take the #1 recurring friction and turn it into one minimal skill or script edit, then gate promotion with a blinded A/B eval (manual or via `promptfoo`):
  - Pair the new variant against the unmodified control on identical `(task, model)` cells in sanitized directories (no meta/grading terms in prompts or paths).
  - Include a negative-control task (e.g. 1-line fix) so edits cannot over-trigger.
  - Run leave-one-out ablation on multi-part edits and delete clauses with zero lift.
  - Verify transcript adherence and zero cross-arm contamination; use a blinded cross-vendor judge with swapped A/B order across 2 passes and check verbosity bias.
  - Keep the edit **only if it wins**.
- Keep the `rstack` repo as the single source of truth (well under preloaded skill budgets) and update installed hosts via `scripts/update.sh`.
