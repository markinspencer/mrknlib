---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-049]
question:
reviewer:
---

## Outcome

The [launch prompt](../Plans/Start.md) gives the user one coordinator for questions,
ticket edits and the integration of parallel worker results.

## Scope

Change the stored instructions only. Preserve dependency setup, authorization,
release checks and the 39 indexed tickets. Keep development paused.

## Acceptance checks

- [x] Verify that eligible independent work can start without a full group finishing.
- [x] Rehearse a status question and an edit affecting one assignment while unrelated work continues.
- [x] Check for stale results, duplicate claims and conflicting writes during integration and recovery.
- [x] Verify the prompt, board, release dependencies and workspace tests. Obtain independent review.

## Context

The coordinator owns the board. Workers report changes and evidence to it.

## Human input

## Progress and verification

Baseline `e61bb5f` passed the board checker and all 15 workspace tests.

In a two-worker rehearsal, the window worker acknowledged a revised resize
check. The shader worker returned its own handoff independently. A stale
working directory surfaced during the exercise. The final prompt supplies
workspaces privately and requires workers to verify their checkout first.

In a disposable board copy, a status query left the notes unchanged. Changing
priority reordered eligible work. Editing T-006 invalidated its old brief and
preserved T-009's claim. T-007 and T-008 became eligible while T-009 was
active. The checker rejected an early T-011 start and inconsistent dependent
states when reopening T-006.

An independent reviewer passed tree `5d6c3c57550c8eaa95f38c7e209af860c864fba3`
before this closure record. The board checker accepted 48 notes, all 15
tests passed and 212 internal links resolved. All 39 release tickets stayed
Ready and the nine review gates held. No product work ran. Message timing
and worker capacity depend on the host.
