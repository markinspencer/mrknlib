---
status: In progress
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-019]
owner: Shape drawing worker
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

Start from the verified sprite branch merged and pushed at cc08b14.
The API worker owns the top-level module, example and public guides
in mrkn-r1-a on codex/t020-shapes. The renderer worker owns Vulkan,
shaders and the shader guide in mrkn-r1-c on codex/t020-renderer.
The verification worker owns the independent tests and scenario in
mrkn-r1-b on codex/t020-checks. Compare clipping and stroke widths
at two camera scales. Check painter order with sprites, compatibility
with prior callers and clean failure recovery. Serialize GPU checks.

## Progress and verification
