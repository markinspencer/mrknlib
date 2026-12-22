---
status: Complete
priority: High
milestone: Project setup
depends_on: [T-054]
owner:
question:
reviewer:
---

## Outcome

Give Jai developers a way to see which raylib capabilities work today, what remains and how each release will prove it.

## Scope

Plan Windows feature parity before any game work. Update the product specification, roadmap, tracker and Release 2 tickets. Keep the implementation, game projects and publication out of this assignment.

## Acceptance checks

- [x] Compare every public raylib 6.2 and raymath function with the tracker. Reject omissions, duplicates and unsupported claims. Account for formats, types and constants separately.
- [x] Follow the specification and roadmap from the project index. Check the Windows targets, evidence required for parity and the boundary before game development.
- [x] Check Release 2 notes, IDs, dependencies, failure cases and milestone reviews. Retain completed work, all required checks and unrelated files. Keep new implementation work unclaimed.
- [x] Verify the combined documents, board and links. Record independent review and address findings.

## Context

[Product specification](../Plans/Specification.md) · [Release 2](../Plans/Release-2.md)

## Human input

## Checkpoint

## Progress and verification

The starting board at `f8eecb8` had 73 valid task notes. All 15 workspace tests passed. The plan changes only Markdown. The existing example and benchmark records for T-057 and T-055 remain intact.

### Review

At `7d137df`, `plan_comments` passed the inventory snippet. `inventory_audit` and `roadmap_audit` held the plan. The corrections cover active render targets, directory counts, string conversion, GIF frames and 19 math constants. The comparison command now precedes the distinct mesh workload. T-082 uses a filled rectangle with a known pixel count. T-070 checks one slot and T-084 retains the full overlapping test.

Fresh reviewers `inventory_recheck` and `backlog_recheck` independently passed `6da0fcef06bcdbfee55ded8c7cc1e7dca1a59640` against `f8eecb8`. They reproduced the inventory and the milestone dependencies, challenged failure cases and confirmed the fixes. No planning findings remain open.

### Checks

- Followed the project index to the specification, roadmap, tracker and release backlog. The scope ends at independently verified Windows parity on Vulkan and Direct3D 12. Game work requires a separate instruction.
- Ran the inventory check in `brain/Plans/Parity/Audit.md` against the pinned sources. All 619 raylib functions and 146 raymath functions matched in order. The initial assessment found 31 mapped, 85 partial, 649 missing and zero verified. A duplicate replacing a missing shape and a wrong quaternion component each failed the check.
- Rendered the Markdown tables and checked every row width. All 765 functions and the five supporting tables appeared. All 428 local links resolved, including 74 anchors.
- Checked all four Release 2 review steps. Withholding any one of the 26 tickets blocked final acceptance. Removing the TrueType dependency failed the graph check. The three conditional tickets depend on Release 2. T-056 is the first eligible task after a separate start instruction.
- On a disposable archive, `python -B verification/check_tasks.py` accepted 82 notes and `python -B -m unittest discover -s verification` passed 15 tests. Repeated intake, question handling, recovery, integration and memory navigation preserved earlier tasks. The board rejected an unchecked completion.
- Local evidence is under `verification/runs/T-076`. This review covers planning. No implementation or runtime parity claim follows from these checks.
