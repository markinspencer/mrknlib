---
status: In progress
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-040]
owner: Direct3D 12 geometry team
question:
reviewer:
---

## Outcome

The same mesh and benchmark consumers can run on Direct3D 12.

## Scope

Match depth conventions, input layouts, instancing, culling and resource lifetime. Reuse the portable scene fixtures.

## Acceptance checks

- [ ] Compare the M6 fixed camera and mixed overlay scene against Windows Vulkan, including near-plane and winding cases.
- [ ] Run M7 workloads on both backends. Check images, visibility and actual draw savings. Report timing differences without assuming numerical parity.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start from main 402011f. dx_depth owns frame integration, depth,
drawing and shaders in mrkn-r1-a on codex/t041-depth. dx_mesh
owns indexed mesh and instance storage and recording in mrkn-r1-b
on codex/t041-mesh. dx_3d_checks owns the public instructions,
M6 and M7 fixtures, comparisons and timings in mrkn-r1-c on
codex/t041-checks. Compare the same sources on both backends.
Serialize desktop use and reserve timed runs for an idle host.
Require fresh independent review of the integrated candidate.

## Progress and verification
