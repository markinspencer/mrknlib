---
status: Ready
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-031]
owner:
question:
reviewer:
---

## Outcome

A developer can reproduce baseline submission and frame costs without a game simulation.

## Scope

Create fixed geometry, camera paths and seeds for 100, 1,000 and 10,000 objects. Include fully visible and partially visible views. Keep a reference submission path.

## Acceptance checks

- [ ] Record host, driver, backend, resolution, presentation mode, warm-up, sample count, visible counts, draw counts and median and p95 frame times.
- [ ] Repeat a run to estimate variance. Save reference images and distinguish measured CPU submission time from GPU duration or unavailable GPU timing.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
