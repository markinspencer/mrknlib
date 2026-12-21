---
status: Ready
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-028]
owner:
question:
reviewer:
---

## Outcome

A caller can upload indexed geometry once and draw it with different transforms.

## Scope

Define positions, indices and texture coordinates for a minimal mesh. Reuse resource lifetimes and the existing camera.

## Acceptance checks

- [ ] Draw a known indexed cube twice with different transforms. Verify distinct positions, UV orientation, visible faces and one shared mesh allocation.
- [ ] Reject invalid index ranges. Retire the mesh after a draw and verify that pending work completes without a stale reference.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
