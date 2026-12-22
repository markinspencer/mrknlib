---
status: In progress
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-027]
owner: 3D camera and depth team
question:
reviewer:
---

## Outcome

A caller can view 3D geometry with predictable projection and occlusion.

## Scope

Document world axes, winding, view and projection conventions, clip depth and viewport conversion. Use simple diagnostic triangles.

## Acceptance checks

- [ ] Render overlapping near and far triangles in both orders. Inspect correct depth ordering, visible front faces and clipping at the near plane.
- [ ] Resize a perspective viewport and compare the projected center and aspect ratio with a reference. Verify a 2D overlay remains correctly aligned.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start on verified M5 main 96e8580. depth_camera owns the camera,
window API, guides and example in mrkn-r1-a on codex/t028-camera3.
depth_vulkan owns the Vulkan backend, shader sources and compiler
script in mrkn-r1-b on codex/t028-depth. depth_checks owns the
verification fixture, instructions and related checks in mrkn-r1-c
on codex/t028-checks. Check overlap in both orders, front faces,
near-plane clipping, resize, aspect and a 2D overlay. Serialize
Vulkan runs and require fresh review of the combined revision.

## Progress and verification
