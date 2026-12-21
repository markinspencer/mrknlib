---
status: In progress
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-020]
owner: Milestone three review
question:
reviewer:
---

## Outcome

An independent consumer can combine shapes, cameras and sprites.

## Scope

Check ordering, batching boundaries, texture lifetime and regressions from the first two milestones.

## Acceptance checks

- [ ] Compare the same mixed scene in normal and reference submission modes. Check transparent edges at a texture switch and camera movement.
- [ ] Repeat texture creation and retirement across frames. Verify resource counts settle after queued work completes.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start from verified main 299faeb. Review the combined changes since
the M2 review at 8bccf20. Three fresh reviewers use separate clean
exports under verification/runs/T-021 on the local Windows checkout.
m3_scene owns the mixed public caller and native regressions in scene.
m3_lifetime owns repeated creation, retirement and failure checks in
lifetime. m3_audit checks the API, architecture, cost and debt, prior
review records and independent image calculations in audit. The scene
reviewer has first use of the desktop. Record all verdicts against the
same revision before opening M4.

## Progress and verification
