---
status: Ready
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-020]
owner:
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

## Progress and verification
