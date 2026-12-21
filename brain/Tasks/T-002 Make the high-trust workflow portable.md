---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-001]
owner:
question:
reviewer:
---

## Outcome

Give a new project the same autonomous engineering workflow as this repository,
including verification, correction, review, recovery and coordination.

## Scope

Update the project workflow. Preserve existing notes, the task board and
the separate global vault. Leave library and game development for a later goal.

## Acceptance checks

- [x] Verify the current project and an empty workspace, and demonstrate a failing check.
- [x] Test a repeatable correction, including proof that the old behavior fails.
- [x] Exercise safe pickup from a checkpoint and coordination without duplicate work.
- [x] Get independent review of the combined changes and check the final files.
- [x] Check that the rules and tools work without local data.

## Context

Build commands and release policy belong to each project. The portable workflow must
also work without pstack, a source control provider or an open Obsidian window.

## Human input

## Progress and verification

Validation initially accepted a copied custom form, a partially checked item and
copied prompts if the original form was missing. Matching the actual form, requiring
it to be present and rejecting partial checks resolved all three cases. Obsidian
displayed the owner of this task.

Two agents ran independently in separate disposable projects. The recovery trial
regenerated a stale report from changed inputs without duplicating a receipt or
modifying another task. The correction trial reproduced two incorrect totals and
added CLI coverage for refunds. The corrected results were 5 and -4. Both agents
left their tasks open for independent review.

The independent workflow and evidence reviewers verified the implementation and
both trials. A fresh reviewer checked the missing-form fix, all 27 files against
the review manifest and all 18 archive entries against their sources. No blocking
findings remained. The review manifest before task closure had SHA-256
`F0ABA58EE311F298C2F002F8836B70C27D93129A61F38F26313FD25BE9BECE79`.

Using the environment in `verification/README.md`,
`python -m unittest discover -s verification` passed 15 tests in this repository
and 13 in the clean workspace. The task checker accepted both boards. No
graphics implementation exists yet, so rendering verification remains future work.
