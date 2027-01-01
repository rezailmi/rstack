# Spikes, Adversarial Critique & Multi-Lead Boundaries

Load this reference before running performance/memory/architecture spikes, calling an external advisor on a genuine design fork, absorbing another session's spike, or coordinating across leads.

## Empirical GO/NO-GO Spikes

Before shipping risky performance, memory, or UX restructures:
1. Run a timeboxed spike on the real target hardware with preregistered GO/NO-GO thresholds.
2. Follow the interleaved ABBA / `hyperfine`, `outputDigest`, error-count, and zero-work rules in [../playbooks/empirical-hillclimb.md](../playbooks/empirical-hillclimb.md), and measure real hardware counters (e.g. macOS `/usr/bin/footprint` `phys_footprint` rather than proxy RSS when GPU memory dominates).
3. Cut NO-GO candidates outright instead of shipping speculative changes.

## Independent Adversarial Critique (Live-Repro Bar)

Never invoke an external advisor CLI on routine bugs (protects shared quota). Invoke it only on genuine architectural forks (new isolation boundaries, protocol/API seams, multi-PR refactors):
1. **Brief with exact codebase facts:** real file paths, empirical constraints, concise word budget.
2. **Critique adversarially:** trace at least 2 real edge cases against actual code; separate what you **keep** from what you **reject/change** and why; treat findings as blocking only when backed by a live repro or failing invariant.
3. **Persist the decision** in the repo's `design-principles` / issue tracker so future sessions and workers inherit the architecture without re-asking.

## Absorbing Spike Handoffs

When another session hands over a spike:
- Split zero-downside engineering levers (directly into the active queue) from product-tradeoff levers.
- Escalate product-tradeoff levers cleanly in Part 6 of the next hourly report instead of blocking zero-downside work.

## Multi-Lead Coordination

- Keep ownership areas disjoint.
- Never kill another lead's processes or delete another lead's worktrees.
- Notify peer leads over the team's coordination channel before touching shared boundaries.
- Report discovered stale worktrees to the peer lead instead of deleting them unilaterally.
