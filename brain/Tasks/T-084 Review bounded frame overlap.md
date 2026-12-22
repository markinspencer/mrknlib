---
status: Ready
priority: Normal
milestone: Conditional frame overlap
depends_on: [T-061, T-062]
owner:
question:
reviewer:
---

## Outcome

Decide whether either renderer benefits from a second frame in flight after the storage and API changes.

## Scope

This separate investigation needs a demonstrated remaining stall, completed Release 2 and explicit authorization. Reproduce the T-063 baseline on the current revision before testing either new path. Review both implementations and the sampler interactions together.

## Acceptance checks

- [ ] Recheck final buffer placement, copies, frame overlap and retirement using traces and rendered output. Exercise pending release, frame cancellation, failed submission and resize with more than one frame outstanding. Repeat the simple loop and host-driven examples from T-069. Neither caller should need to know the queue depth.
- [ ] Repeat baseline, residency-only and candidate comparisons with the same camera, work and device. Check startup and memory cost alongside sustained throughput and slow paced frames. Reject a default chosen solely by average FPS.
- [ ] Repeat the T-070 solid mesh comparison with an explicit white texture on both backends. Exercise resize, renderer failure, restart and multiple frames in flight. Verify no per-frame texture upload, additional native draws or leaked resources. Show the removed caller lifecycle steps.
- [ ] Alternate samplers on one handle across overlapping frames. Inspect instanced and culled meshes plus a pixel-art sprite, atlas edge, target and text overlay. Check order, state isolation, documented defaults and grouping of compatible draws.
- [ ] Apply the [performance rule](../Plans/Release-2.md#performance-comparisons) per backend. Check completed frames, queue bounds and paced tails. A wait moved elsewhere is not an improvement. Keep the simpler path when benefit is absent.
- [ ] Record the fresh reviewer, candidate, commands, captures, timings and verdict. Recheck all findings and both renderer lifetimes before accepting a change.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [Frames](../../verification/scenarios/frames.md) · [Geometry](../../verification/scenarios/geometry.md) · [Benchmark](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
