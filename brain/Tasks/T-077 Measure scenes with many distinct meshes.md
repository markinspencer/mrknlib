---
status: Ready
priority: High
milestone: M10 Baselines
depends_on: [T-056]
owner:
question:
reviewer:
---

## Outcome

Find out how much CPU time a scene spends looking up different meshes while drawing the same image.

## Scope

Extend the paired comparison with 1,000 scalar draws. Use identical geometry, texture, transforms and draw order. Vary the number of distinct live mesh handles. Leave the storage and lookup code unchanged.

## Acceptance checks

- [ ] Run with one reused handle, then 100 and 1,000 distinct handles. Hold the live allocation set constant and report the reused handle position. Confirm 1,000 indexed draws and the same reference pixels on Vulkan and Direct3D 12.
- [ ] Measure queueing and command recording apart from startup and paced frames using the [comparison protocol](../Plans/Release-2.md#performance-comparisons). Vary the traversal order. Rerun the complete comparison on both backends with these cases included before T-058. Report uncertainty even if the effect is small.
- [ ] Reject a disposable comparison that drops a draw or substitutes the single handle for the diverse case. Check distinct IDs in an untimed trace and retain the original quad and grid runs.
- [ ] Retire and replace one queued mesh. Confirm the pending picture stays intact and the stale handle fails on reuse. Record whether the evidence justifies later lookup work.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [Benchmark](../../verification/scenarios/benchmark.md) · [Grid](../../verification/scenarios/large-mesh.md) · [Meshes](../../verification/scenarios/mesh.md)

## Human input

## Checkpoint

## Progress and verification
