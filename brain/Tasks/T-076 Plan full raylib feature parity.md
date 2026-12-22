---
status: In progress
priority: High
milestone: Project setup
depends_on: [T-054]
owner: Parity planning coordinator
question:
reviewer:
---

## Outcome

Give Jai developers a way to see which raylib capabilities work today, what remains and how each release will prove it.

## Scope

Plan Windows feature parity before any game work. Update the product specification, roadmap, tracker and Release 2 tickets. Keep the implementation, game projects and publication out of this assignment.

## Acceptance checks

- [ ] Compare every public raylib 6.2 and raymath function with the tracker. Reject omissions, duplicates and unsupported claims. Account for formats, types and constants separately.
- [ ] Follow the specification and roadmap from the project index. Check the Windows targets, evidence required for parity and the boundary before game development.
- [ ] Check Release 2 notes, IDs, dependencies, failure cases and milestone reviews. Retain completed work, all required checks and unrelated files. Keep new implementation work unclaimed.
- [ ] Verify the combined documents, board and links. Record independent review and address findings.

## Context

[Product specification](../Plans/Specification.md) · [Release 2](../Plans/Release-2.md)

## Human input

## Checkpoint

The coordinator owns the plans, task notes, navigation and integration on codex/plan-parity. The baseline is f8eecb8, which includes the completed T-055 and T-057. Keep the existing review results. Workers cover the public headers in separate Markdown tables. Compare the combined tables with the pinned headers, check the board and request fresh review before closing. No implementation is authorized here.

## Progress and verification

The baseline checker accepted 73 notes and the 15 workspace tests passed.
