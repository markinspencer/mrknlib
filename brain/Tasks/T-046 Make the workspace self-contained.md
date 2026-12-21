---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-004]
question:
reviewer:
---

## Outcome

A developer can verify this checkout and follow its instructions in isolation.

## Scope

Keep project guidance, navigation and verification local. Preserve the task form,
dashboard, optional shared memory connection and all release ticket decisions.
Do not begin library development.

## Acceptance checks

- [x] Run the board checker and regression suite on a clean export of this checkout.
- [x] Verify that local guidance and skills resolve inside the project and that a broken link fails.
- [x] Confirm all 41 release tickets remain Ready and the project index and memory link still work.

## Context

Verification previously relied on a duplicate copy of the workspace files.
Project instructions and the release prompt also assigned maintenance outside
the scope of this library.

## Human input

## Progress and verification

Baseline `e12d9be` passed 15 tests with the full workspace present.

A clean export containing only project files exposed the original dependency.
The board checker passed but the comparison tests failed. The replacement
checks in `verification/test_workspace.py` caught the stale README link.
In a disposable export they also rejected a missing target and a relative
link to an existing file outside the checkout.

After cleanup, `python verification/check_tasks.py` accepted 46 notes and
`python -m unittest discover -s verification` passed all 15 tests in isolation.
All 41 release tickets matched their original contents and remained Ready.
The nine review dependencies, project index and optional shared memory
connection passed their checks. No library work started.

An independent workspace reviewer passed tree
`7e3d2ba74b9ed5aef5f5ddea3d2f9cdc4d6b5ed0` before this closure record.
The automated link checks cover the entry documents and installed skills.
The separate clean-export check also resolved 213 local Markdown links.
No blocking findings remained.
