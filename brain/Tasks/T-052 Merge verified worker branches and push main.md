---
status: In progress
priority: High
milestone: Project setup
depends_on: [T-050]
owner: Git workflow
question:
reviewer:
---

## Outcome

Each worker develops on an isolated local branch. The coordinator merges
reviewed changes and pushes completed, verified work to origin/main.

## Scope

Update the project instructions and launch prompt for the authorized Git
workflow. Keep the 39 release tickets, milestone checks and review rules.
Publishing releases, deployments and changes to remotes stay out of scope.

## Acceptance checks

- [ ] Confirm that workers commit only their own tested changes locally and the coordinator alone edits the board, merges and pushes main.
- [ ] Rehearse a passing merge and a failed or stale candidate on disposable copies. Check that pending changes stay off the remote and a changed remote tip is preserved.
- [ ] Run the workspace scenario, board checks and independent review. Verify the remote main commit after pushing.

## Context

[Coordination rules](../../AGENTS.md) and [launch prompt](../Plans/Start.md).

## Human input

The user explicitly authorized this change and pushes of previously
completed and verified local commits.

## Checkpoint

The workflow worker owns instructions in mrkn-r1-flow on work/t052-workflow
at f5df688. A separate verifier owns disposable workflow checks. Only the
coordinator integrates and sends verified commits to origin/main.

## Progress and verification

The coordinator repeated the consumer, shader and board checks and all 15
tests before pushing the first five local commits. The remote reported f5df688.
