---
status: Complete
priority: High
milestone: Project setup
depends_on: [T-050]
owner:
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

- [x] Confirm that workers commit only their own tested changes locally and the coordinator alone edits the board, merges and pushes main.
- [x] Rehearse a passing merge and a failed or stale candidate on disposable copies. Check that pending changes stay off the remote and a changed remote tip is preserved.
- [x] Run the workspace scenario, board checks and independent review. Verify the remote main commit after pushing.

## Context

[Coordination rules](../../AGENTS.md) and [launch prompt](../Plans/Start.md).

## Human input

The user explicitly authorized this change and pushes of previously
completed and verified local commits.

## Checkpoint

Worker branch work/t052-workflow merged through verify/t052. The coordinator verified origin/main at 9fc5836 after the push. No release or deployment took place.

## Progress and verification

The coordinator repeated the consumer, shader and board checks and all 15
tests before pushing the first five local commits. The remote reported f5df688.

The worker committed d544222. The coordinator compared all three files
against the merge and checked the [Git workflow](../../AGENTS.md#git-workflow).
The [workspace scenario](../../verification/scenarios/workspace.md) used
isolated local branches and a disposable bare remote. The server rejected
a stale push. Reconciliation preserved the accepted and competing commits,
excluded the failed work, and left only main at the verified SHA df2329e.
Resuming did not duplicate the merge. Staged and untracked work survived.

Independent reviewer review_workflow_final passed the actual merge
`9fc583685c54c01e795e9e5b9d2a9c4e47fcbd11`. The reviewer verified the
three workflow files against the rehearsal, checked that the incomplete
task failed and the corrected task passed, and restored the history bundle.
The board checker accepted 50 notes and all 15 tests passed. Local evidence
is in `verification/runs/T-052/scenario/resume-d695e10/` and
`verification/runs/T-052/review-final/`. The real origin/main SHA matched
the reviewed merge, independently of the disposable remote.
