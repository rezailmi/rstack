# Multi-PR Sprint Playbook (Two-Wing Org Chart)

Use when running a sustained multi-PR sprint, parallel wave, or continuous autonomous lead loop. Skip for bounded single-thread fixes (anti-ceremony brake).

## 1. Two-Wing Org Chart & Role Boundaries

Every persistent responsibility splits cleanly across two wings under the Maintainer (who approves design and product decisions). All six specialist roles spawn ephemeral agent workers on demand and tear them down when done.

### Researcher Wing (Strictly Read-Only; `READ_ONLY=1` in `spawn-codex.sh`)
1. **Backlog (`--role backlog`):** Triages issues against live `origin/main`, closes stale tickets with proof, and enforces the claim-first + file-overlap gate for humans and agents.
2. **Research (`--role research`):** Runs empirical probes and GO/NO-GO gates (`BUILD`, `SPIKE`, `REFRAME`, `REJECT`).
3. **Formalizer (`--role formalizer`):** Turns approved asks into checkable specs, deletions, and disjoint `< 400`-line slices.

### Engineering Manager Wing (Isolated Worktrees)
1. **Executor (`--role executor`):** Non-perf work (bugs, features, refactors, UI, CI fixes) with Shift-Left checks (`ship-pr.md`). Never merges.
2. **Perf Demon (`--role perf-demon`):** Performance/memory/CI hillclimbs with ABBA/`hyperfine`, `outputDigest` parity, work counters, and stop gates (`empirical-hillclimb.md`). Never merges.
3. **PR Pusher (`pr-pusher`, optional split off Lander):** Owns the single pre-push gate, PR open/update, `<= 4` open-PR cap, automated/bot review tracking, and triggering ONE exact-HEAD proof after reviews pass. Never writes or merges to `main`.
4. **Lander (`--role lander`, `RSTACK_LANDER_SLOTS=1`):** **The ONLY writer to `main`.** Pure serialized merge queue (single-PR or 2-3 PR batched staging with bisect fallback), post-merge `main` fast-forward, worktree pruning, and red-`main` `O(log N)` bisect.

## 2. Priority Stack (Top to Bottom Unless Maintainer Reorders)

1. **`main` red** -> Lander freezes non-fix merges; run `O(log N)` `git bisect` to isolate culprit; forward-fix first.
2. **Active signed release** -> protect the build machine and complete every release gate.
3. **Direct maintainer asks & High-priority security, data-loss, or correctness bugs** (`Executor`).
4. **Measured speed, memory, or fidelity hillclimbs** (`Perf Demon` + [empirical-hillclimb.md](./empirical-hillclimb.md)).
5. **Medium/Low backlog** (`Backlog` verifies on current `main` first; close stale issues with proof).

## 3. Ephemeral Swarm Routing, Caps & Scheduling

- **Builders (`executor` / `perf-demon`):** Ephemeral CLI workers in isolated git worktrees via [../scripts/spawn-codex.sh](../scripts/spawn-codex.sh) (`--backend auto` with Codex -> Claude quota fallback), zero file overlap, `< 400-500` product lines per slice. Pre-code dependent slices locally and queue on `[ready-to-push]`.
- **Researcher wing & blinded cross-family review:** Read-only subagents or `spawn-codex.sh --role backlog|research|formalizer` (opposite model family for PR review, with builder identity stripped). Never start native `/swarm` unprompted; use `/swarm` only when the user explicitly invokes it.
- **Single-pass checks & push-before-proof:** builders run targeted bounded tests + changed-file lint; auditors inspect diffs without rerunning passing tests; `pr-pusher` runs the single pre-push gate and waits for automated reviews to pass before requesting ONE exact-HEAD real-app receipt; **Lander** merges cleanly without blocking on upstream pushes/reviews.
- **Batched Lander queue (when CI capacity is tight):** combine up to 3 reviewed, disjoint PRs on a staging commit (or GitHub Merge Queue), run CI once, land all if green, or bisect only the failing PR.
- **Continuous CI / system diagnosis (optional `looper`):** steer `cicd-looper`/`system-looper` via `orders.md` and read only their 1-line `LANDED`/`BROKEN`/`ASK`/`QUIET` closeout.
- **Queued local scheduling & RAM caps:** `spawn-codex.sh` queues by resource class (`RSTACK_BUILDER_SLOTS=3`, `RSTACK_RUST_SLOTS=1`, `RSTACK_READONLY_SLOTS=4`, `RSTACK_LANDER_SLOTS=1`, `RSTACK_MIN_FREE_MIB=3072`, or `RSTACK_SCHEDULER_CMD`). Never overlap compiled builds (`rustc`) with heavy real-app/Electron proofs inside a constrained cgroup; hold open ready PRs at `<= 4` (`<= 2` heavy/compiled). Effort: `low` (`< 25` lines/docs), `medium` (focused bugs/CI/review), `high` (coordinator/concurrency/stateful/perf).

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
