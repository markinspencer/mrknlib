---
status: Ready
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-017]
owner:
question:
reviewer:
---

## Outcome

An application can create a texture from RGBA pixels and load a documented image format.

## Scope

Start with RGBA8 and one common format such as PNG. Define ownership, origin, row stride, filtering and safe release.

## Acceptance checks

- [ ] Use an asymmetric, odd-width image. Compare each corner to known pixel values after upload using a readback or diagnostic draw.
- [ ] Reject truncated input without leaks. Release a referenced texture, finish pending frames and verify stale handles cannot alias a new texture.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
