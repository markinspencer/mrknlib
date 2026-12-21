---
status: Ready
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-027]
owner:
question:
reviewer:
---

## Outcome

A caller can view 3D geometry with predictable projection and occlusion.

## Scope

Document world axes, winding, view and projection conventions, clip depth and viewport conversion. Use simple diagnostic triangles.

## Acceptance checks

- [ ] Render overlapping near and far triangles in both orders. Inspect correct depth ordering, visible front faces and clipping at the near plane.
- [ ] Resize a perspective viewport and compare the projected center and aspect ratio with a reference. Verify a 2D overlay remains correctly aligned.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
