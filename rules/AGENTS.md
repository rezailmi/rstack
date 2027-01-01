# rstack (auto-invoke)

Auto-invoke the `rstack` entry-point skill (`~/.agents/skills/rstack/SKILL.md`) for engineering tasks: bug fixes, features, refactors, performance/memory/CI hillclimbs, parallel PR waves, reviews, and shipping.

If the active repository provides a repo-specific orchestration overlay skill or `AGENTS.md`, load it alongside `rstack` for repo paths, budgets, and local tooling.

When delegating to any subagent or CLI worker, direct it to read `~/.agents/skills/rstack/worker.md` (and the repository's `AGENTS.md`) first. For CLI builders, launch through `~/.agents/skills/rstack/scripts/spawn-codex.sh`, which injects `worker.md`, role boundaries, and the Shift-Left gate automatically.

Precedence: maintainer instructions and the repository's `AGENTS.md` always win over `rstack`.
