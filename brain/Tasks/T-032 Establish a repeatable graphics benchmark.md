---
status: In progress
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-031]
owner: Graphics benchmark team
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

M6 passed on main 66d5769. benchmark_driver owns the Jai runner and
raw timing in mrkn-r1-a on codex/t032-benchmark. benchmark_scene
owns workload geometry, cameras and reference pixels in mrkn-r1-b
on codex/t032-scenes. benchmark_report owns repeat analysis, host
records and guides in mrkn-r1-c on codex/t032-report. Compare known
pixels and observed counts, then measure all six workloads twice or
more. Separate validation and timing. Require fresh independent
reviews on the integrated revision.

## Progress and verification
