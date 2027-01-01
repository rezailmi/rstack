---
name: rstack
description: >-
  Portable engineering and orchestration entry-point skill: two-wing Researcher
  + Engineering Manager org chart (Backlog, Research, Formalizer / Executor,
  Perf Demon, Lander), empirical ABBA hillclimbs, direction-only CLI swarming,
  Shift-Left pre-push checks, blinded cross-family review, and single-writer
  serialized merges. Auto-invoke for engineering tasks, bug fixes, features,
  refactors, perf hillclimbs, parallel PR waves, reviews, and shipping.
---

# rstack

Single project-agnostic entry-point skill for engineering workflows across **Decide -> Enforce -> Split -> Land -> Improve**. Code, types, scripts, and tests enforce mechanics; this file routes triggers to the smallest role, playbook, or companion skill.

If the current repository defines a repo-specific overlay skill or `AGENTS.md`, load it alongside `rstack` for repo paths, budgets, tooling, and forbidden lists.

## Org Chart (Two-Wing Ephemeral Model)

```text
Maintainer (approves design & decisions)
├── Researcher Wing (strategy & priorities; strictly read-only, never touches main)
│   ├── Backlog     — triages issues, checks live origin/main staleness, gates claims
│   ├── Research    — empirical evals, live probes, GO/NO-GO gatekeeper
│   └── Formalizer  — turns approved asks into checkable specs & <400-line slices
│          ^ Chat                    PRs v
│        Human Collaborators (claim an issue first)
└── Engineering Manager Wing (builds, PR reviews, landings; isolated worktrees)
    ├── Executor    — everything except performance (Shift-Left; never merges)
    ├── Perf Demon  — all things performance (ABBA / hyperfine + work counters; never merges)
    └── Lander      — ONLY writer to main (serialized 1-slot merge queue)
            ↓ all 6 roles spawn ephemeral agent swarms on demand ↓
```

- **Hard separation:** Researcher wing roles (`--role backlog|research|formalizer`) are mechanically forced read-only in [scripts/spawn-codex.sh](./scripts/spawn-codex.sh). Engineering Manager builders (`--role executor|perf-demon`) never merge or push to `main`. **Lander** (`--role lander`, `RSTACK_LANDER_SLOTS=1`) is the sole serialized writer to `main`.
- **Claim-first boundary:** Both human collaborators and ephemeral builders claim an issue through `Backlog` (checking assignment, live `origin/main` staleness, and open PR file overlap) before mutating code.
- **Decide once, codify forever:** When a repo lacks `design-principles`, `project-goals`, or `empirical-research` guidance, interview the maintainer once to create short one-page files. Whenever a new product or architecture fork is resolved, record the rule in those files so agents do not ask again.
- **Anti-ceremony brake:** Never spawn the full org chart for a bounded fix. Scale roles strictly to the shape of the work below.

## Non-Negotiables

- **First move:** restate the goal and pick the smallest execution pattern below. Never spawn a swarm or extra review ceremony for a bounded one-thread change.
- **Starting any subagent or CLI worker:** ensure it reads [worker.md](./worker.md) and the repo `AGENTS.md` first. Launch CLI workers through [scripts/spawn-codex.sh](./scripts/spawn-codex.sh) with `--role <backlog|research|formalizer|executor|perf-demon|lander>`, which enforces read-only sandboxes, worktree isolation, single-writer `lander` locking, and the Shift-Left gate automatically.
- **Direction, not prescription:** state the problem, target metric, owned paths, hard constraints, and verification bar. Never dictate step-by-step code recipes.
- **Delete before adding:** whenever evaluating or proposing new modules, layers, UI controls, or rewrites, first check what existing code, deps, prose rules, or paths can be deleted or consolidated instead, and delete superseded paths in the same PR.
- **Root causes over crutches:** do the hard, right thing and fix root causes instead of adding workarounds. Treat caching, timeouts, limits, and caps as crutches until the underlying code is fast.
- **Push hot paths to physics limits; leave cold bugfixes simple:** on hot paths and scale, never accept the first working result. Compute the hardware limit (bandwidth, cycles, cores, or frame time), iterate until near it, and keep only measured gains. Leave cold bugfixes simple.
- **Fast local, heavy CI, modern tools:** run only changed-scoped fast checks locally (changed-file lint/typecheck, nearest tests, changed-crate/package checks) and leave full workspace, integration, and E2E suites to CI. Default to modern agent-speed tools (`oxlint`/`oxfmt`, `tsgo`/`bun`, `uv`, `vite`/`rolldown`, `cargo nextest` + `sccache`, `hyperfine`) over slower legacy equivalents. Queue local parallel work through `spawn-codex.sh`'s FIFO slot scheduler (or a host scheduler via `RSTACK_SCHEDULER_CMD`) instead of saturating the machine.
- **Anti-ceremony brake:** the bar stated for the task is the whole bar.
- **Prove every number:** never claim a speedup or regression from code reading or one noisy run. Verify `outputDigest`, `errors == 0`, work counters, and interleaved ABBA (or `hyperfine`) runs before shipping.
- **Blinded independent review, no self-review:** builders never sign off on their own PRs; cross-family reviewers receive the spec, diff, and verification evidence without builder/model identity, and block only on live repros or concrete broken invariants (2-round cap).
- **Falsifiable recommendations & execution candor:** on every non-trivial fork, scope choice, or readiness call, lead with the decision, state the strongest concrete case against it, call out what can be deleted or simplified instead, and explicitly name what was not verified (`measured` vs `inferred`). State plainly when a suggested edit was not applied or verified.

## Pick the Smallest Pattern That Fits

```text
Shape of the work?
├── Small, bounded edit in one thread? -> Single thread (no worker, no extra review ceremony).
├── Backlog triage, stale issue, or claim check? -> Researcher wing: --role backlog (read-only).
├── New ask, unfamiliar legacy code, or design fork? -> Researcher wing: --role research -> --role formalizer.
├── Hard bug or regression? -> diagnose root cause first, then --role executor + playbooks/ship-pr.md.
├── One focused non-perf bug or feature? -> --role executor + blinded cross-family review + Lander (ship-pr.md).
├── Performance, memory, payload, or CI speedup? -> --role perf-demon + playbooks/empirical-hillclimb.md + Lander.
├── Repeatable checklist across many targets? -> scripted workflow fan-out.
└── Multi-PR sprint / continuous autonomous lead? -> Full two-wing org chart: playbooks/multi-pr-sprint.md.
```

## Optional Companion Skills (Load Only When Installed & Trigger Matches)

- **Researcher wing:** `empirical-research` (live `origin/main` `BUILD`/`SPIKE`/`REFRAME`/`REJECT` gate), `design-principles` (repo tradeoffs), `project-goals` (executable subsystem metrics), `grilling` (stress-test a plan), `codebase-design` (deep modules & seams), `domain-modeling` (glossary & ADRs), `prototype` (throwaway prototype for forks).
- **Engineering Manager wing:** `diagnosing-bugs` (hard bugs/regressions), `tdd` (red-green-refactor), `code-review` (standards + spec review), `pr` (PR body), `decision-log` (visual HTML walkthrough/morning report), `looper` (System/CI/CD looper rounds).
- **Repo overlays:** load any repo-specific lead/orchestration skill defined for the active project.

## Autonomy & Delegation

- **Just do reversible work:** triage issues, run read-only research, formalize specs, run checks, inspect PRs, create isolated worktrees, and launch ephemeral builders/reviewers without asking.
- **Always pause for irreversible actions:** design/product approvals, force-push to shared branches, deploys/releases, destructive data deletion, or external messages.
- **Candor over agreement:** push back when an idea does not earn its place, grounded in code, types, or measurements.
- **Swarm & model routing:**
  - **Code builders (`executor`, `perf-demon`):** CLI workers in isolated worktrees via [scripts/spawn-codex.sh](./scripts/spawn-codex.sh) (`--backend auto` runs Codex CLI and automatically falls back to Claude CLI on quota/rate limits; override defaults via `RSTACK_CODEX_MODEL`, `RSTACK_CLAUDE_MODEL`, `RSTACK_BACKEND`, `--model`, or `--claude-model`).
  - **Researcher wing (`backlog`, `research`, `formalizer`) & blinded cross-family review:** read-only subagents or `spawn-codex.sh --role backlog|research|formalizer` (use a different model family from the builder for PR review). Fresh subagents by default unless reusing live local state/checkout.
  - **Lander (`lander`):** coordinator or serialized `--role lander` worker (`RSTACK_LANDER_SLOTS=1`), the only actor permitted to write or merge to `main`.
  - **Native `/swarm`:** only when the user explicitly invokes `/swarm`; never start or inspect a native swarm unprompted.

## Writing the Reply

Short declarative sentences with no em dashes. Lead with the decision or user-visible change, and use clickable `file://` links.

## Playbooks

Match the task to a playbook and open it before starting:

- **[playbooks/multi-pr-sprint.md](./playbooks/multi-pr-sprint.md):** Two-wing Researcher + Engineering Manager org chart, claim-first collaborator gate, priority stack, concurrency caps (`<= 4` open ready PRs, `<= 2` heavy/compiled), single-writer batched Lander queue, and `decision-log` HTML handoffs.
- **[playbooks/ship-pr.md](./playbooks/ship-pr.md):** Executor/Perf Demon Shift-Left pre-push checks, stateful property tests, diff-scoped fault injection, blinded cross-family review (2-round cap), and Lander's fail-closed merge gate.
- **[playbooks/empirical-hillclimb.md](./playbooks/empirical-hillclimb.md):** Perf Demon multi-wave performance, memory, and CI hillclimbs with interleaved ABBA / `hyperfine` harnesses, work counters, disjoint `< 400`-line slices, blinded cross-family review, and real-hardware stop gates.

## Evolve

- **Enforce & delete prose:** periodically audit `AGENTS.md` and skill files; move every rule a type, lint, or test can enforce into code, delete the prose sentence, and plant deliberate bugs to verify the check catches them.
- **Eval every skill edit:** turn recurring session friction into one minimal skill or script edit, gate promotion with a blinded A/B eval on real tasks, and delete clauses with zero lift.
- **Single source of truth:** keep the `rstack` repo canonical and update installed runtimes via `scripts/update.sh`.

## Safety Invariants

- Never edit a repository's primary checkout directly for delegated builds; always work in isolated git worktrees with absolute paths.
- Only **Lander** writes or merges to `main`; never run `sudo`, `rm -rf`, `git stash`, `--no-verify`, force push, or kill processes by name.
- Detach long remote/release commands (`start_new_session=True` + log file), bound stdout (`| head`/`| tail`), and never print secrets or tokens.

## References (Read On Demand)

- [references/hourly-report.md](./references/hourly-report.md): `:50` handoffs, `:00` 6-part hourly reports, even-hour Strategy, multi-PR `decision-log` HTML handoffs.
- [references/self-improvement.md](./references/self-improvement.md): `system-looper`/`cicd-looper` rounds, prose-to-check distillation, `O(log N)` bisect on red `main`, PR outcome tracking, blinded skill ablation.
- [references/spikes-and-advisor.md](./references/spikes-and-advisor.md): GO/NO-GO spikes, adversarial advisor critique on genuine architectural forks, multi-lead boundaries.
