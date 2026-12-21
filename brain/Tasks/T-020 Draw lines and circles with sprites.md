---
status: Ready
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-019]
owner:
question:
reviewer:
---

## Outcome

A user can combine common solid shapes with textured drawing.

## Scope

Add lines and circles beside rectangles, with documented stroke, fill and degenerate cases. Reuse the drawing path where useful.

## Acceptance checks

- [ ] Inspect a known grid of outlines and fills at two camera scales. Verify thickness, clipping and a defined zero-radius result.
- [ ] Interleave shapes with textured geometry in a test fixture. Verify that changes in drawing state preserve visible order.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
