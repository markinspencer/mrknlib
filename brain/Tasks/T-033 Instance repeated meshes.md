---
status: In progress
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-032]
owner: Mesh instancing team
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

Start from the verified T-032 reference on main 603caaf.
instance_api owns public calls, capture, the module guide and
a mixed drawing scenario in mrkn-r1-a on codex/t033-instances.
instance_vulkan owns GPU recording, shaders and shader checks in
mrkn-r1-b on codex/t033-vulkan. instance_bench owns paired timing,
image, count and split checks in mrkn-r1-c on codex/t033-benchmark.
Compare full and sparse views at all sizes. Keep reference runs,
serialize device checks and timed measurements, and obtain fresh
independent review of the combined revision.

## Progress and verification
