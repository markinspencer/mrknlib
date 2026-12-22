---
status: Ready
priority: High
milestone: M12 GPU memory and frame pacing
depends_on: [T-059]
owner:
question:
reviewer:
---

## Outcome

Read static meshes from fast GPU memory on repeated draws, without asking the caller to pick a heap, stage a copy or wait for the GPU.

## Scope

Select device-local vertex and index storage on Vulkan and DEFAULT storage on Direct3D 12. Use T-059 for transfers. Allow a direct write to suitable device-local memory where supported and justified. Keep transient vertices and instances independent.

## Acceptance checks

- [ ] Record actual Vulkan flags and memory type, Direct3D heap type and bound ranges on a discrete GPU. Show that repeated draws read the final buffer with no recurring mesh upload. Exercise the staged path even on a host with mappable local memory.
- [ ] Check placement fallback or a useful failure under allocation pressure. Retain documented input limits, immediate array reuse, stale-handle rejection, release while queued, replacement and resize behavior. Inspect captures on both renderers.
- [ ] Use T-056 to compare the M11 pre-upload revision and the M10 workload. Match images and work counts at equivalent settings on each backend. Demonstrate a reduction beyond noise on the bandwidth-limited workload. Report startup, peak memory, small-mesh cost and paced tails separately. Investigate any regression.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Mesh checks](../../verification/scenarios/mesh.md) · [Instances checks](../../verification/scenarios/instances.md) · [Benchmark checks](../../verification/scenarios/benchmark.md)

Do not require host-visible device-local memory. The experimental Vulkan placement was available on one GPU. A combined memory type is not portable.

## Human input

## Checkpoint

## Progress and verification
