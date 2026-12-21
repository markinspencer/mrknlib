---
status: Ready
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-039]
owner:
question:
reviewer:
---

## Outcome

Existing 2D consumers work on either Windows backend through the same public API.

## Scope

Map geometry uploads, descriptors, shaders, textures, targets, fonts and draw batching to Direct3D 12. Preserve logical coordinates and color conventions.

## Acceptance checks

- [ ] Run M1 through M5 fixtures on both Windows backends. Compare positions, ordering, alpha, text, target orientation and native draw counts.
- [ ] Inspect a forced batch split and target resize under pending work. Require safe retirement, no validation defects and useful shader errors.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
