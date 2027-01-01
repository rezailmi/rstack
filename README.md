# rstack

A portable, project-agnostic engineering and orchestration plugin for **Antigravity (`agy`)**, **Codex CLI (`codex`)**, and **Claude CLI (`claude`)**.

`rstack` enforces a two-wing **Researcher + Engineering Manager** workflow across any Git repository: read-only empirical triage and formalization on one side, isolated worktree execution, blinded cross-family review, ABBA performance hillclimbs, and single-writer serialized landings on the other.

## Two-Wing Org Chart

```text
Maintainer (approves design & decisions)
├── Researcher Wing (strategy & priorities; strictly read-only)
│   ├── Backlog     — triages issues, checks staleness, gates claims
│   ├── Research    — empirical evals, live probes, GO/NO-GO gatekeeper
│   └── Formalizer  — formalizes approved asks into checkable specs
│          ^ Chat                    PRs v
│        Human Collaborators (claim an issue first)
└── Engineering Manager Wing (builds, PR reviews, landings; isolated worktrees)
    ├── Executor    — everything except performance (Shift-Left; never merges)
    ├── Perf Demon  — all things performance (ABBA / hyperfine + work counters)
    └── Lander      — sole serialized writer to main (single-writer merge queue)
```

All six roles spawn ephemeral agent workers on demand via `skills/rstack/scripts/spawn-codex.sh --role <role>`, mechanically enforcing:

- Read-only sandboxes for Researcher wing roles (`backlog`, `research`, `formalizer`).
- Git worktree isolation for writable builders (blocks direct edits on any repo's primary checkout).
- Single-writer serialization (`RSTACK_LANDER_SLOTS=1`) for `lander`.
- FIFO resource-class slot queueing and Linux cgroup-aware memory-floor backpressure.
- Automatic Codex CLI -> Claude CLI fallback on usage/rate limits (`--backend auto`).
- Mandatory Shift-Left pre-push checks, fault-injection guards, and fast-local / heavy-CI separation.

## Contents

- `plugin.json`, `.codex-plugin/plugin.json`, `.claude-plugin/plugin.json`: native plugin manifests.
- `.agents/plugins/marketplace.json`: native Codex plugin marketplace catalog.
- `rules/AGENTS.md`: portable auto-invoke rule loaded by Antigravity.
- `skills/rstack/`: entry-point skill (`SKILL.md`), worker rules (`worker.md`), playbooks (`multi-pr-sprint.md`, `ship-pr.md`, `empirical-hillclimb.md`), references (`hourly-report.md`, `self-improvement.md`, `spikes-and-advisor.md`), and role-enforcing worker launcher (`scripts/spawn-codex.sh`).
- `scripts/update.sh`: one-command installer and updater across `agy` and `codex`.

## Quick Start (Linux or macOS)

```bash
git clone https://github.com/rezailmi/rstack.git ~/Developer/rstack
~/Developer/rstack/scripts/update.sh
```

To update later:

```bash
~/Developer/rstack/scripts/update.sh
```

## Adapting `rstack` to Any Repository

`rstack` works out of the box on any Git/GitHub repository without editing the plugin:

1. **Repo conventions live in your repo's `AGENTS.md`** (plus an optional repo-specific overlay skill). Maintainer instructions and the repository's `AGENTS.md` always win over `rstack`.
2. **Bootstrap decision files once:** If your repo does not yet have `design-principles`, `project-goals`, and `empirical-research` docs/skills, ask your agent to interview you and generate one-page versions in your repo so agents stop re-asking settled tradeoffs.
3. **Optional environment hooks for `spawn-codex.sh`:**
   - `RSTACK_CODEX_MODEL` / `RSTACK_CLAUDE_MODEL` / `RSTACK_BACKEND` (`auto` | `codex` | `claude`): choose default worker models and CLI backend.
   - `RSTACK_BUILDER_SLOTS`, `RSTACK_RUST_SLOTS`, `RSTACK_READONLY_SLOTS`, `RSTACK_LANDER_SLOTS`, `RSTACK_MIN_FREE_MIB`: tune concurrency and memory headroom.
   - `RSTACK_OVERLAP_CMD`: custom file-overlap command (defaults to `package.json`'s `lanes:overlap` script if present, otherwise checks open PRs via `gh`).
   - `RSTACK_PRS_CMD`: custom open-PR slot counter (defaults to `gh pr list --state open --author "@me"`).
   - `RSTACK_HEAVY_FILE_REGEX`: regex classifying heavy/compiled PRs for the `<= 2` heavy PR cap (defaults to Rust files `(\.rs$|Cargo\.(toml|lock)$)`).
   - `RSTACK_STATEFUL_REGEX`: regex auto-enabling `--stateful` property-test requirements for edited paths.
   - `RSTACK_SCHEDULER_CMD`: delegate queuing to an external host scheduler (such as `infinitary`).

## License

MIT — see [LICENSE](./LICENSE).
