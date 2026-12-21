---
status: Ready
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-033]
owner:
question:
reviewer:
---

## Outcome

The renderer can skip geometry known to be invisible without losing visible content.

## Scope

Use conservative bounds and a deterministic reference switch. Keep spatial simulation out of the library.

## Acceptance checks

- [ ] Compare culling on and off for a fixed camera path, including near-plane intersections and objects touching each frustum edge. Preserve visible pixels.
- [ ] Record fewer submitted instances for the sparse view and quantify overhead in the fully visible view using the M7 benchmark.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
