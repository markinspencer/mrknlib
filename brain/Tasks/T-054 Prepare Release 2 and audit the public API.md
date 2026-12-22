---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-045]
owner:
question:
reviewer:
---

## Outcome

Give developers a Release 2 backlog for large meshes, smooth frames and less work in a separate Jai program.

## Scope

Research the current module, a real consumer and published APIs. Write the recommendations, release index and Obsidian tickets. Leave the library, games, tools, Release 1 records and remotes alone.

## Acceptance checks

- [x] Compare each requested performance change with Release 1 and the flight experiment. Give each change a specific ticket and an observable failure case.
- [x] Trace each API proposal to a caller, a public reference or a documented contract. Include tradeoffs and a check for existing behavior.
- [x] Validate task notes, relative links and prerequisite order. Simulate missing work and failed reviews. Verify existing notes are unchanged.
- [x] Obtain independent review of the planning files and record the result. Leave all release work Ready and unclaimed.

## Context

[Release 2](../Plans/Release-2.md) · [API review](../Plans/API-review.md)

## Human input

## Checkpoint

Planning is complete. Release 2 work remains unclaimed. The release index
defines the scope for a separate start instruction.

## Progress and verification

The starting revision was `aac9329`. The original board passed with 51
notes and all 15 workspace tests passed. The flight report and both
backends support the storage investigation. The report separates serialized
frame cost from paced results. The API review connects eight proposals
to caller work, prior contracts and 14 upstream references.

The board checker accepted 73 notes. All 15 tests passed again. The
local planning checklist reported zero problems. The 21 Ready tickets
contain 71 unchecked acceptance items. After this planning task, T-055
and T-057 are eligible together. Withholding each card in turn blocked
its milestone review and all later milestones. All 268 local link
occurrences checked in the changed files resolved, including vault
navigation. The 51 previous task files retained their Git blobs.

Independent reviewer r2_audit passed tree
`a276f3504d80de09b69f05b85fe79411f53a1f00` against `aac9329`.
The reviewer checked the source findings and the flight report,
validated the task graph and tested missing reviews and premature
starts. There were no blocking findings. Reviewer r2_docs_comments
confirmed the 26 changed files contain documentation only. The only
subsequent change is this task's closure record.

To repeat the board checks, follow the verification guide in `verification/README.md`.
The local graph check is `.codex/pstack-runs/release-2-planning/verify.py`.
Pass the planning tree as its only argument from this checkout at the
matching revision. The API sketches and performance work are unimplemented.
No GPU comparison or application change was part of this planning task.

### Developer experience takes priority

The user removed the Release 1 compatibility requirement for Release 2.
T-057 now compares first-use designs. M11 covers the developer workflow
before M12 changes GPU storage and scheduling. A replacement API takes
its callers and examples with it. Reference programs run on their own
revisions so comparisons still cover the same behavior and workload.

Reviewer r2_dx_audit passed planning tree
`25d8cdf2a63719fec69ec0e9458b1bca14263e43` against `5e5ee04`.
The reviewer found no remaining source compatibility requirements and
confirmed the revised dependencies reject premature starts and cycles.
Reviewer r2_dx_comments found no code or workaround issues.

All 15 workspace tests passed. The board has 73 notes including 21 Ready
Release 2 tasks with 73 acceptance checks. All 268 local links checked
in the planning set resolved. Withholding any release task blocked its
review and later milestones. The review order is T-058, T-069, T-063,
then T-075. The previous graph script describes the original plan only.
Usability and GPU checks still require an authorized implementation run.
