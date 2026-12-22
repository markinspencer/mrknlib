---
status: Ready
priority: High
milestone: M12 GPU memory and frame pacing
depends_on: [T-069]
owner:
question:
reviewer:
---

## Outcome

Upload immutable vertex and index data on devices where the CPU cannot map the final buffer. A caller can still free both arrays when mesh creation returns. Keep staging and completion details out of the caller.

## Scope

Add a bounded staging path to both backends. Exercise it through real mesh creation before selecting the default placement in T-060. Reuse existing transfer facilities where safe. Keep scheduling at one frame for this step.

## Acceptance checks

- [ ] Force the staged path independently of host memory layout. On Vulkan verify a transfer to a device-local buffer and visibility to vertex and index reads. On Direct3D 12 verify the upload copy to a DEFAULT resource and the transition out of COPY_DEST.
- [ ] Upload several meshes around a staging capacity boundary and interleave textures. Overwrite caller data immediately. Draw each mesh on the first possible frame and check asymmetric colors and index order. Verify reuse waits for the last copy and large valid meshes still work.
- [ ] Force a failed allocation or transfer. Reject a partial handle, reclaim safe allocations and preserve pending ones through completion. Verify recovery, release before first use, close and reopen with clean diagnostics.
- [ ] Record peak temporary bytes, upload time and native transfers apart from draw timing. Reconcile the benchmark's old upload-count expectations with observed transfers. Keep every pixel and geometry check.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Mesh checks](../../verification/scenarios/mesh.md) · [Textures checks](../../verification/scenarios/textures.md) · [Benchmark checks](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
