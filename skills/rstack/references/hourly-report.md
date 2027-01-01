# Hourly Reports & Decision-Log Handoffs

Load this reference when posting `:50` tracker handoffs, `:00` hourly reports, even-hour Strategy checks, or assembling a multi-PR `decision-log` HTML report.

## Hourly Report Contract

- **At `:50`:** update `## Handoff` (resumable by any fresh session) and `## Report` in the sprint, System, and CI/CD tracking issues.
- **At `:00`:** post all 6 parts directly in chat (plain text, short mobile-friendly lines, full clickable URLs; never just a link; never block autonomous execution waiting for answers):
  1. **Done:** merged/closed work stated as user-visible outcomes, with full PR and issue URLs.
  2. **Count:** merged this hour + today, open ready PRs (`<= 4`), active workers, concrete remaining queue + honest ETA.
  3. **Right work?** State what you started, stopped, or reprioritized, or why the current focus is optimal.
  4. **Blockers & Self-Improvement:** measured waits/reruns, root fixes shipped (codebase, tooling, and skills), and before/after numbers.
  5. **Next:** concrete milestones for the coming hour.
  6. **For the maintainer:** only calls requiring maintainer authority (money, releases, auth, product tradeoffs, destructive cleanup), or `"nothing"`.
- **Every even hour (local time):** append `### Strategy` answering with measured evidence + concrete action:
  - *Are we doing the right work?*
  - *Scale up or down?*
  - *Shift focus?*
  - *Missing anything big?*

## Multi-PR Decision-Log Handoff Report

Follow [../playbooks/multi-pr-sprint.md#5-decision-log-handoff-multi-pr-ui--morning-reports](../playbooks/multi-pr-sprint.md#5-decision-log-handoff-multi-pr-ui--morning-reports) for initializing the external run dir, per-worker `--decision-log` files, report assembly, offline verification, and delivery.
