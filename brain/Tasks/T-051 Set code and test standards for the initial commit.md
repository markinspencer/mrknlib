---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-050]
question:
reviewer:
---

## Outcome

Workers and reviewers apply the same [code and test standards](../../AGENTS.md#code-and-test-standards)
from the first commit.

## Scope

Update the project rules and the [coordinator prompt](../Plans/Start.md).
Consolidate the approved project state into a single initial commit on main.
Preserve the 39 release tickets and leave development paused.

## Acceptance checks

- [x] Check the dependency issue exception and the test quality rule against good and bad examples.
- [x] Confirm workers receive both rules, reviewers enforce them and required evidence stays mandatory.
- [x] Run workspace checks on a clean export and obtain independent review.
- [x] Verify a recoverable local copy of the previous history and a parentless snapshot containing the reviewed files.

## Context

Earlier setup records identify the revisions that were reviewed at the time.
Those identifiers refer to the history before consolidation.

## Human input

## Progress and verification

The initial inventory found 13 commits on main, no other published branches
or tags and a clean checkout. The board checker and all 15 tests passed.

The code comment and independent workflow reviews passed the staged rules.
An applicable upstream issue link beside a workaround qualifies. Narration
and links to general documentation do not. No source comments needed removal.

In a disposable export, removing the required reviewer check caused
`test_human_and_completion` to fail. Renaming a private helper kept all 15
tests green. The task checker rejected an incomplete card and accepted the
corrected one. The release retained all 39 Ready tickets and nine review gates.

The recovery bundle restored all 13 earlier commits in an isolated repository.
The snapshot check requires a single root with no parents and a tree identical
to the verified index. Only the two instruction files and this record changed.
