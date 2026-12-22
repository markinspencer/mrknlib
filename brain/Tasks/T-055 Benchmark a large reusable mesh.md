---
status: In progress
priority: Normal
milestone: M10 Baselines
depends_on: [T-054]
owner: Large mesh benchmark
question:
reviewer:
---

## Outcome

Expose the cost of drawing the same large indexed mesh for many frames. Keep the small-object reference so a fix for one workload cannot hide a regression in the other.

## Scope

Extend the graphics benchmark with deterministic generated geometry with about three million submitted triangles, a smaller control and an asymmetric textured reference. Reuse the same mesh across frames. Keep private assets and game code out of the fixture.

## Acceptance checks

- [ ] Build the same external caller on both Windows backends. Record input hashes, resolution, fixed camera, index counts, bounds and material. Overwrite the source arrays immediately after upload. Verify known pixels, depth and winding on the first and a later frame.
- [ ] Confirm native index and instance counts in an untimed trace. Remove a visible section in a disposable copy. The image check must reject it even if the draw count stays the same.
- [ ] Save an optimized pre-change run with setup time, uploaded bytes and steady frame intervals separated. Reproduce the workload on a clean checkout without the game. Retain the original full and sparse cases and the instance split checks.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Mesh checks](../../verification/scenarios/mesh.md)

The six-index quad in `verification/fixtures/benchmark_scene.jai` isolates submission cost. It exercises little vertex bandwidth.

## Human input

## Checkpoint

Start at c143b5a. large_mesh owns the deterministic benchmark and
its checks on codex/r2-large-mesh. Work on CPU first. Coordinate
exclusive GPU access for the two native runs and separate tracing
from optimized timings. Keep original quad coverage.

## Progress and verification
