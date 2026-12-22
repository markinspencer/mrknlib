---
status: In progress
priority: Normal
milestone: Project setup
depends_on: []
owner: Workflow coordinator
question:
reviewer:
---

## Outcome

Keep coordination and every project review on Astra Extra High. Use less expensive
workers for bounded assignments without losing independent review or verification.

## Scope

Configure Codex for this repository and update the delegation rules and workspace
checks. Leave personal settings, library code, the release backlog and game work alone.

## Acceptance checks

- [ ] Verify the project selects Astra Extra High for coordination and fresh reviews. Check that a routine worker default cannot count as a review.
- [ ] Verify Sol Medium for routine work and tests, Sol High for complex work and Luna Low for documentation and exploration. Document escalation and concurrency.
- [ ] Run the workspace scenario on a disposable copy, check the task board and obtain an independent review of the integrated workflow.

## Context

[Coordination](../../AGENTS.md#coordinate-independent-work) and [workspace checks](../../verification/scenarios/workspace.md).

## Human input

## Checkpoint

The coordinator owns the board, project configuration and workflow on
`codex/agent-workflow`. The base is `c6a5e3b`. Check the installed Codex settings,
exercise the roles on independent work, then verify the combined files and request a
fresh review. No release work or publishing is authorized.

## Progress and verification

Before the change the checker accepted 83 notes and all 15 workspace tests passed.
