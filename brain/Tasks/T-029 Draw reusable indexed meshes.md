---
status: Complete
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-028]
owner:
question:
reviewer:
---

## Outcome

A caller can upload indexed geometry once and draw it with different transforms.

## Scope

Define positions, indices and texture coordinates for a minimal mesh. Reuse resource lifetimes and the existing camera.

## Acceptance checks

- [x] Draw a known indexed cube twice with different transforms. Verify distinct positions, UV orientation, visible faces and one shared mesh allocation.
- [x] Reject invalid index ranges. Retire the mesh after a draw and verify that pending work completes without a stale reference.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified indexed draws, texture orientation, shared storage and retirement.

## Progress and verification

### Integrated changes

- mesh_vulkan `8fc466b`, mesh_api `ea74421` and mesh_checks `171d6d4`
  combined on `codex/verify-t029` over `b1504f8`. Run the
  [indexed mesh scenario](../../verification/scenarios/mesh.md) and
  [shader checks](../../verification/scenarios/shaders.md). Local proof
  lives under `verification/runs/T-029/`. Worker reports are in
  `vk/`, `api/` and `checks/`.
- One immutable buffer holds 24 vertices and 36 indices. Each draw
  captures a transform and opaque tint. The shader uses the same
  texture lookup as sprites. Triangles and meshes share depth within
  a view. Releasing a handle immediately rejects new draws while
  preserving queued work.
- At the first example color, blue 178 multiplied by tint 101 gave
  70 where the reference rounded to 71. The example uses 177 to
  avoid that rounding boundary. The module guide documents precision
  near a half step. RGB checks stayed exact.

### Independent review

review_mesh_gpu and review_mesh_api passed
`c9de478c721b1f72b7fe70d4cd31bac5d36ad06e`. See `native/verdict.txt`
and `offline/verdict.txt`.

- Both 512 by 384 images matched all 393,216 pixels, including the
  four visible cube faces, quarter turn, perspective and depth on
  both sides of a white triangle. The replacement triangle covered
  2,880 tinted pixels. Disabling perspective correction changed 407
  pixels. Mirroring U changed 16,397. Truncating the draw to three
  indices failed at (64,144).
- The two indexed draws used the same 624-byte buffer, mapped once,
  with indices starting at byte 480. Three invalid index arrays
  returned diagnostics and zero handles. A queued release rejected
  a stale draw and a repeated release. Creating a distinct 72-byte
  mesh before submission preserved both cube draws. The native trace
  confirms successful fence waits before both buffers were freed.
- An oblique camera, near and far clipping, reflection, growth by 24
  live meshes and release after submission passed. The public example
  matched all twelve probes. At 640 by 360, four edge pixels differed
  from continuous geometry. The device's eight-bit subpixel grid
  predicted all four. At 800 by 480 all 384,000 pixels matched after
  resize and restore.
- Windows x64, RTX 2060 at 96 DPI. All 121 Vulkan instances in 100
  native logs passed synchronization and lifetime checks. The earlier
  frame guards, depth, 2D scenes, shader recovery and diagnostics
  passed. Simulated allocation and driver failures recovered.
  Input used addressed SDL events and window messages.
- Ten SPIR-V modules validated. DXIL vertex and pixel signatures
  agreed. Removing the position input compiled but failed the linkage
  check. Direct3D 12 runtime checks belong to M9. All 30 examples
  and fixtures built. External imports, compatibility checks, 50
  task notes and all 15 tests passed.
