---
status: Ready
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-032]
owner:
question:
reviewer:
---

## Outcome

Repeated compatible meshes can share native draws while preserving per-instance transforms and color.

## Scope

Add an internal instanced path or simple bulk call justified by the benchmark. Preserve ordering constraints and handle capacity splits.

## Acceptance checks

- [ ] Compare images, object counts and transform colors with the reference across all three sizes. Force a split at a batch boundary.
- [ ] Show fewer native draws for the 1,000-object compatible case. Repeat matched timing runs and explain any measured regressions.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
