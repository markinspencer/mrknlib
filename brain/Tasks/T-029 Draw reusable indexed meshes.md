---
status: In progress
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-028]
owner: Indexed mesh team
question:
reviewer:
---

## Outcome

A caller can upload indexed geometry once and draw it with different transforms.

## Scope

Define positions, indices and texture coordinates for a minimal mesh. Reuse resource lifetimes and the existing camera.

## Acceptance checks

- [ ] Draw a known indexed cube twice with different transforms. Verify distinct positions, UV orientation, visible faces and one shared mesh allocation.
- [ ] Reject invalid index ranges. Retire the mesh after a draw and verify that pending work completes without a stale reference.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start from verified T-028 main c96a07f. mesh_api owns public calls,
3D drawing, guides and the cube example in mrkn-r1-a on
codex/t029-mesh-api. mesh_vulkan owns native buffers, fences, shaders
and shader compilation in mrkn-r1-b on codex/t029-mesh-vulkan.
mesh_checks owns the fixture, scenarios and verification guide in
mrkn-r1-c on codex/t029-mesh-checks. Check one shared allocation,
visible faces, UVs, transforms, invalid ranges and retirement after
queued draws. Serialize hardware tests. Require fresh independent
review on the integrated revision.

## Progress and verification
