---
status: In progress
priority: Normal
milestone: Project setup
depends_on: [T-086]
owner: Workflow coordinator
question:
reviewer:
---

## Outcome

Let independent workers continue while Astra integrates reviewed commits. Preserve
the work, evidence and approvals needed to recover safely from interruptions.

## Scope

Improve the local Git workflow before Release 2. Automate repeatable coordination
and document the remaining decisions. Leave existing checkouts, library code, the
release backlog and the real remote unchanged.

## Acceptance checks

- [ ] Use the board to select authorized, unblocked work by priority. Prevent overlapping assignments, isolate build outputs and reuse up to three clean worker checkouts.
- [ ] Queue exact tested commits and release capacity for new work before review ends. Reject unowned changes and detect stale or conflicting inputs without losing work.
- [ ] Combine compatible results for a fresh independent review, reuse only valid evidence, and retire only verified merged branches. Preserve coordinator control of main and publishing.
- [ ] Exercise recovery and the full workspace scenario against a disposable local remote. Run project checks and record fresh review of the integration.

## Context

[Git workflow](../../AGENTS.md#git-workflow) and [workspace scenario](../../verification/scenarios/workspace.md).

## Human input

## Checkpoint

The coordinator owns the board and integration on `codex/t087-parallel`, starting at
`cc6e67f`. Inspect the existing task reader and Git conventions, compare
assignment designs, then verify a local tool with isolated checkouts. No Release 2 work
or real push. Keep tests separate from existing worktrees.

## Progress and verification

At the baseline, 84 notes validated and all 15 workspace tests passed.
