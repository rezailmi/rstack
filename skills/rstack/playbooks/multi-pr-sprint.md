# Multi-PR Sprint Playbook (Two-Wing Org Chart)

Use when running a sustained multi-PR sprint, parallel wave, or continuous autonomous lead loop. Skip for bounded single-thread fixes (anti-ceremony brake).

## 1. Two-Wing Org Chart & Role Boundaries

Every persistent responsibility splits cleanly across two wings under the Maintainer (who approves design and product decisions). All six specialist roles spawn ephemeral agent workers on demand and tear them down when done.

### Researcher Wing (Strategy & Priorities; Strictly Read-Only)
Never mutates files, pushes branches, or writes to `main`. Enforced mechanically by `spawn-codex.sh --role backlog|research|formalizer` (`READ_ONLY=1`).

1. **Backlog (`--role backlog`):** Triages issues against live `origin/main`, closes already-solved or stale tickets with proof, and enforces the **claim-first gate** for both human collaborators and agent builders (verifying issue claim/assignment plus open PR file overlap before work starts).
2. **Research (`--role research`):** Runs empirical probes, unfamiliar-code explanations, evals, and GO/NO-GO gatekeeping (`BUILD`, `SPIKE`, `REFRAME`, or `REJECT`) grounded in live code, metrics, and the repo's `design-principles` / `project-goals`.
3. **Formalizer (`--role formalizer`):** Converts approved asks and design decisions into checkable requirements: exact acceptance bar, invariants, non-goals, proof command, deletions to make, and disjoint `< 400`-line slices ready for Engineering Manager intake.

### Human Collaborators (Claim First)
- Discuss scope, strategy, and triage with **Researcher** (Chat / Backlog).
- **Claim an issue before writing code** so Backlog keeps human and agent file ownership disjoint.
- Submit **PRs** to **Engineering Manager** for blinded review and **Lander** integration.

### Engineering Manager Wing (Builds, PR Reviews & Landings)
Takes formalized, claimed slices from the Researcher wing and ships them through three specialized lanes:

1. **Executor (`--role executor`):** Everything except performance (bugs, features, refactors, UI, tests, CI fixes). Runs isolated CLI worker swarms with Shift-Left pre-push checks (`ship-pr.md`). Never pushes to `main` or merges.
2. **Perf Demon (`--role perf-demon`):** All things performance (latency, memory, payload, CI speed). Auto-enables `--perf` ABBA / `hyperfine` harnesses, `outputDigest` parity, `errors == 0`, work counters, and real-hardware stop gates (`empirical-hillclimb.md`). Never pushes to `main` or merges.
3. **Lander (`--role lander`):** **The ONLY writer to `main`.** Serialized through `RSTACK_LANDER_SLOTS=1`. Owns the fail-closed merge queue (single-PR or batched 2-3 PR speculative testing with bisect fallback), exact-SHA verification, post-merge `main` fast-forward, and red-`main` freeze + `O(log N)` bisect.

## 2. Priority Stack (Top to Bottom Unless Maintainer Reorders)

1. **`main` red** -> Lander freezes non-fix merges; run `O(log N)` `git bisect` to isolate culprit; forward-fix first.
2. **Active signed release** -> protect the build machine and complete every release gate.
3. **Direct maintainer asks & High-priority security, data-loss, or correctness bugs** (`Executor`).
4. **Measured speed, memory, or fidelity hillclimbs** (`Perf Demon` + [empirical-hillclimb.md](./empirical-hillclimb.md)).
5. **Medium/Low backlog** (`Backlog` verifies on current `main` first; close stale issues with proof).

## 3. Ephemeral Swarm Routing, Caps & Scheduling

- **Builders (`executor` / `perf-demon`):** Ephemeral CLI workers in isolated git worktrees via [../scripts/spawn-codex.sh](../scripts/spawn-codex.sh) (`--backend auto` with Codex -> Claude quota fallback), zero file overlap, `< 400-500` product lines per slice. Pre-code dependent slices locally and queue on `[ready-to-push]`.
- **Researcher wing & blinded cross-family review:** Read-only subagents or `spawn-codex.sh --role backlog|research|formalizer` (opposite model family for PR review, with builder identity stripped). Never start native `/swarm` unprompted; use `/swarm` only when the user explicitly invokes it.
- **Batched Lander queue (when CI capacity is tight):** Rather than pushing 2-3 PRs simultaneously and thrashing shared CI runners, either serialize pushes or let Lander combine up to 3 already-reviewed, disjoint PRs onto a staging commit (or GitHub Merge Queue), run CI once on the exact combined tree, land all if green, or bisect and kick back only the failing PR.
- **Continuous CI / system diagnosis (optional `looper` skill):** Steer `cicd-looper` and `system-looper` via `orders.md` and read only their 1-line `LANDED` / `BROKEN` / `ASK` / `QUIET` closeout.
- **Queued local scheduling & caps:** `spawn-codex.sh` queues jobs by resource class (`RSTACK_BUILDER_SLOTS=3`, `RSTACK_RUST_SLOTS=1`, `RSTACK_READONLY_SLOTS=4`, `RSTACK_LANDER_SLOTS=1`, `RSTACK_MIN_FREE_MIB=3072`, or delegate to a host scheduler via `RSTACK_SCHEDULER_CMD`). Hold open ready PRs at `<= 4` (`<= 2` heavy/compiled) with zero overlapping files. Effort: `low` (`< 25` lines/docs), `medium` (focused bugs/CI/review), `high` (coordinator/concurrency/stateful/architecture/perf).

## 4. Cold-Start Bootstrap

1. Fast-forward base checkout (`git pull --ff-only origin main`).
2. Start any standing watches defined by the repo overlay (memory/swap, `main` CI watch, hourly timer).
3. Run `Backlog` / `Research` triage on unclaimed work, formalize non-trivial slices with `Formalizer`, then enqueue disjoint `Executor` and `Perf Demon` workers through `spawn-codex.sh`.
4. Feed verified, independently reviewed PRs through **Lander**.
5. Read [../references/hourly-report.md](../references/hourly-report.md) for `:50` handoffs and `:00` hourly reports, and [../references/self-improvement.md](../references/self-improvement.md) for self-improvement rounds.

## 5. Decision-Log Handoff (Multi-PR, UI & Morning Reports)

Use the optional `decision-log` skill alongside implementation whenever running a multi-PR sprint, overnight/morning build, or UI/product tradeoff wave. Skip for bounded single-thread fixes with no taste forks (anti-ceremony brake).

1. **Initialize before mutating code:** create one external run directory outside the repo (`python3 "$tool" init "$RUN_DIR" --title "..."`) and capture `origin/main` Before screenshots or short clips while the baseline still exists. For ongoing runs, check `python3 "$tool" status "$RUN_DIR"` and resume there.
2. **Isolate per-worker notes:** pass `--decision-log "$RUN_DIR/decisions-<worker>.md"` to `spawn-codex.sh` so each parallel worker appends only to its own file (never share one file across workers). Log only meaningful unprompted choices (`choice`, `reason`, `alternatives` tagged `built`/`tested`/`previous`/`considered`), findings with retests, raw metrics (statistic, sample size, units, environment), and check results. Never log explicit user instructions or fabricate alternatives.
3. **Update continuously and mark shipped honestly:** fold worker logs into `journal.jsonl`, attach reviewed Before/After stills and playable clips, use `verified` for tested local builds, and reserve `shipped` strictly for PRs after **Lander** confirms merge.
4. **Verify and deliver one offline `report.html`:** build and verify offline across wide light, narrow light, and wide dark viewports (`0` errors, `0` overflow, all media decoded), then deliver one direct link alongside the main result, tradeoffs, and unverified limits.
