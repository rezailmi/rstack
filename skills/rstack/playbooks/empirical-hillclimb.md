# Empirical Hillclimb & ABBA Wave Playbook (`Perf Demon`)

Use for sustained, measurable speed, memory, payload, or CI improvements across one or more PR waves. **Research** grounds the baseline and GO/NO-GO spike, **Perf Demon** (`--role perf-demon`) executes disjoint optimization slices, and **Lander** (`--role lander`) owns the serialized merge gate.

## 1. Compute the Physics Limit & Ground the Baseline (`Research`)

1. **Compute the hardware ceiling first:** before writing code on any hot path or scale bottleneck, estimate the physical limit in bandwidth, cycles, cores, syscalls, or frame time (e.g. `16.7 ms` at 60fps / `8.3 ms` at 120fps, NVMe read bandwidth, core count). Never accept the first working speedup; iterate until near the hardware limit and keep only measured gains. Leave cold bugfixes simple.
2. **Reject crutches & micro-cache theater:** fix the underlying algorithm, data layout, allocation storm, or redundant I/O before reaching for a cache; reject `< 2 ms` total per user action/build micro-caches against fixed CI/review cost.
3. **Measure live bottlenecks first:** collect real CI step timings, live RPC/IPC call counts, subprocess traces (e.g. `GIT_TRACE2_EVENT`), payload sizes, or real hardware memory (`phys_footprint` on macOS, not RSS alone).
4. **Cross-family synthesis on genuine architectural forks:** when choosing a multi-PR wave direction (e.g. whether to rewrite a subsystem or split modules), get independent critiques from two model families grounded in live repo measurements, then cut speculative rewrites and low-leverage ideas outright.
5. **Prioritize cross-boundary eliminations over isolated micro-tuning:** removing `N+1` round-trips, redundant subprocesses, eager directory/hash walks, or giant serialized payloads beats micro-optimizing a loop that accounts for 1% of wall time.

## 2. Build and Freeze the Speedometer First

- For CLI, build, or startup commands where a custom driver is unnecessary, use **`hyperfine`** (`--warmup`, `--export-json`, comparing baseline vs. candidate on identical inputs).
- For in-process subsystems or complex pipelines, ship a repeatable benchmark harness as PR #1 before tuning code.

Every custom benchmark driver emits one JSON line to **stderr** (e.g. `eprintln!` in Rust to avoid stdout lint failures):
- `elapsedNs`: wall time of the timed work
- `operations`, `successfulOperations`, `errors` (`errors == 0` required)
- `outputDigest`: cryptographic hash of normalized output (must match baseline byte-for-byte; faster-but-wrong is an immediate fail)
- `workCounters`: concrete work performed (IPC/DB calls, parses, subprocess spawns, file hashes, bytes) to rule out zero-work shortcuts

### Interleaved ABBA Rules
- Run mirrored blocks: **`A, B, B, A`** across at least 8-10 blocks (or 5+ alternating `A, B` runs for heavy end-to-end flows) so warmup, caching, and thermal drift cancel out inside every block.
- Require a `GO` verdict: 95% confidence interval strictly above zero and noise width smaller than the effect.
- **Contention check:** never accept or reject a PR from a single run executed while compilers or parallel builders are saturating the host. When a worker reports a surprising elapsed delta with improved work counters, rerun cleanly in isolation (3+ repeats or full ABBA) before deciding whether to fix, keep, or drop.

## 3. Slice into Disjoint Waves and Spawn `Perf Demon` Workers

1. **Slice strictly `< 400` product lines per PR** with zero file overlap across parallel tracks (`Formalizer` / `Backlog` claim gate).
2. **Create isolated git worktrees** and track each slice in the repo's issue tracker before spawning.
3. **Launch CLI builders via `scripts/spawn-codex.sh --role perf-demon`** (auto-enables `--perf`; add `--rust` for Rust slices, `--stateful` for state machines, `--overlap "<paths>"`, `--effort high`).
4. **Brief by direction only:** state the measured baseline, target work counters / invariant, owned files, deletions to check, and required benchmark driver. Never dictate line-by-line code structure.

## 4. Verify & Inspection-Only Review Before Push #1

Before pushing any worker's local commit:
1. **Verify ABBA numbers:** confirm `outputDigest` parity, `errors == 0`, real work/time deltas, and the 5-item Cache/FS Checklist ([ship-pr.md](./ship-pr.md#1-shift-left-before-push-1-executor--perf-demon)) on any caching/FS PR.
2. **Single-pass checks:** builders run targeted bounded tests + changed-file lints; auditors inspect diffs without rerunning passing tests; the push gate runs the repo's changed-file check once right before push.
3. **Blinded cross-family review:** read-only reviewer from another model family checks parity, invalidation/concurrency races, and hygiene; fix concrete defects before Push #1.

## 5. Ship Through `pr-pusher` & Lander

Follow [ship-pr.md](./ship-pr.md): hold `<= 4` open ready PRs (`<= 2` heavy/compiled), let `pr-pusher` run the single push gate + automated reviews before triggering ONE exact-HEAD real-app receipt, and let **Lander** serialize merges and fast-forward `main`.

## 6. Real-Hardware Stop Gate Between Waves

After a wave lands, **do not automatically start another micro-optimization wave.**
1. Re-measure live CI wall time and test the real packaged app on target user hardware (startup latency, idle CPU, real footprint).
2. Only launch a next wave if real hardware or live CI measurements prove a remaining bottleneck users or builders actually feel.

## Report Format

Lead with a compact table (`Issue | PR / Commit | Before -> After | Work Saved | Status`), then state:
1. Strongest case against pushing further / caveats.
2. What was deleted alongside the optimization.
3. Explicitly what was **not verified** (untested OS/hardware paths, deferred full suites).

For multi-wave or morning handoffs, also fold raw ABBA `metric` entries (statistic, sample size, units, environment), findings/retests, and real-hardware proof into the active [decision-log](./multi-pr-sprint.md#5-decision-log-handoff-multi-pr-ui--morning-reports) offline `report.html`.
