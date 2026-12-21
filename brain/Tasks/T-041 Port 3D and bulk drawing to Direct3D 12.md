---
status: Ready
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-040]
owner:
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

## Progress and verification
