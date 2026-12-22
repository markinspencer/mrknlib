---
status: Complete
priority: Normal
milestone: Project setup
depends_on: []
owner:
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

- [x] Verify the project selects Astra Extra High for coordination and fresh reviews. Check that a routine worker default cannot count as a review.
- [x] Verify Sol Medium for routine work and tests, Sol High for complex work and Luna Low for documentation and exploration. Document escalation and concurrency.
- [x] Run the workspace scenario on a disposable copy, check the task board and obtain an independent review of the integrated workflow.

## Context

[Coordination](../../AGENTS.md#coordinate-independent-work) and [workspace checks](../../verification/scenarios/workspace.md).

## Human input

## Checkpoint

## Progress and verification

Before the change the checker accepted 83 notes and all 15 workspace tests passed.

### Effective settings

- On `63972aa`, Codex CLI 0.179.0 accepted strict configuration. The app server's
  `config/read` attributed all six settings to the project. With an isolated Luna Low
  default, a trusted copy started an ephemeral coordinator on Astra Extra High.
  The untrusted control ignored project settings.
- The [role check](../../verification/scenarios/workspace.md#codex-roles) showed the
  five expected model and effort pairs and four total slots. Both Windows PowerShell
  and PowerShell 7 listed the roles. Removing the reviewer left Sol Medium available
  but no named reviewer. The comparison caught a reviewer downgraded to Medium.
  Restoring the file restored Astra Extra High.
- This existing chat exposed explicit model and effort controls. Used those with
  fresh contexts for `workflow_map` (Luna Low, read-only exploration) and
  `agent_workflow_review` (Astra Extra High). Checked Sol and the documentation
  role through Codex's role listing. No library assignments ran. Independent
  review is a coordinator responsibility. The task checker cannot enforce it.

### Workspace and review

- On a disposable archive, simulated repeated intake, human input, resumption,
  separate outputs, integration, memory cleanup and completion. The checker rejected
  a Complete note with an unchecked item, then accepted the corrected record.
  Existing task files stayed byte-identical. All 15 tests passed and 84 notes validated.
- Fresh reviewer `agent_workflow_review` passed `c6a5e3b..63972aa` with no blocking
  findings. The reviewer reran the workspace scenario, including the missing and
  downgraded reviewer cases. Local evidence is in `verification/runs/T-086/`.
