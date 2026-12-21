---
status: Ready
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-018]
owner:
question:
reviewer:
---

## Outcome

A caller can draw, scale, rotate and tint an image or a subregion.

## Scope

Support source rectangles, origin, sampling and alpha blending. Maintain painter order across texture changes.

## Acceptance checks

- [ ] Draw distinct atlas cells with nearest sampling. Inspect rotation and tint against a reference without neighboring texels bleeding in.
- [ ] Alternate textures while blending overlapping sprites. Compare to ordered single draws and verify compatible consecutive sprites batch.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
