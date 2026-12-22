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

The coordinator owns integration on codex/plan-parity over f8eecb8. The header tables from codex/parity-core, codex/parity-drawing and codex/parity-models are integrated. The full recount matched 619 raylib functions and 146 raymath functions. The board accepted 82 notes. Run the disposable graph, link and workspace checks and obtain independent review before closure. Only planning is authorized.

## Progress and verification

The baseline checker accepted 73 notes and the 15 workspace tests passed.
