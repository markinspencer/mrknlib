---
status: Complete
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-027]
owner:
question:
reviewer:
---

## Outcome

A caller can view 3D geometry with predictable projection and occlusion.

## Scope

Document world axes, winding, view and projection conventions, clip depth and viewport conversion. Use simple diagnostic triangles.

## Acceptance checks

- [x] Render overlapping near and far triangles in both orders. Inspect correct depth ordering, visible front faces and clipping at the near plane.
- [x] Resize a perspective viewport and compare the projected center and aspect ratio with a reference. Verify a 2D overlay remains correctly aligned.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The camera, depth, clipping and overlay checks passed on Windows Vulkan.

## Progress and verification

Run the [camera checks](../../verification/scenarios/camera3.md)
and [shader checks](../../verification/scenarios/shaders.md).
Local commands and evidence are under `verification/runs/T-028/`.
Workers depth_camera, depth_vulkan and depth_checks supplied the
camera API, Vulkan depth path and independent fixture on `e5daa0b`,
`0af3f35` and `2838341`.

- The near orange triangle covered the far blue triangle in both
  orders. Reversing the order changed only the identifying tag.
  The teal face crossing the near plane began on row 144, then row
  216 after resize. The reversed face stayed hidden. A coplanar
  second face lost the tie. A second view reset depth.
- The view from (4,2,1) looking down negative X placed the center
  at (256,128) in a 512 by 256 window and (288,192) at 576 by 384.
  The blue triangle grew from 128 to 192 pixels on both axes.
  The white overlay stayed centered. The four fixture captures
  matched all 704,512 pixels. Disabling writes and moving the near
  plane failed at (383,33) and (127,33). Restoring them passed.
- A repeat of the T-013 input error appeared in the draft example.
  Two Space taps before a poll made `pressed` true once, so pixel
  (330,180) was teal instead of coral. The example now changes view
  only for odd `press_count`. The [grouped input check](../../verification/scenarios/camera3.md#check-space-presses-between-polls)
  covers two taps, one down, repeat, release, three taps and Escape.
  See `camera/original.log` and `camera/native.log` for the failing
  and passing window-addressed SDL replays.
- The original DXIL pixel input put color at register 0 while the
  vertex stage wrote register 1. Including the position in the pixel
  input signature aligned both stages. The guide checks the DXIL
  signatures. All eight SPIR-V modules and the effect manifest
  stayed byte-identical. Direct3D 12 rendering remains in M9.

### Independent review

review_depth_gpu and review_depth_api both passed
`6219c573b322b95f8b169f3d0488e1b341f743e5` against `2b09b4a`.
See `native/verdict.txt` and `offline/verdict.txt`.

- A separate scanline calculation confirmed all four fixture images,
  both sloped, intersecting triangle frames and the example at 640 by
  360 and 800 by 480. A 90-degree camera roll and switching between
  2D, 3D and an offscreen 2D target preserved the expected pixels.
  The example showed the expected view after minimize and restore.
  Unfocused keyboard messages timed out. Tests used addressed SDL
  events for Space and Escape. No physical keyboard test.
- Over four frames the trace showed 12 draws, one 972-byte vertex
  buffer and one D32 depth image per size. Forced D16 and X8_D24
  fallback runs passed. The 2D-only scenes allocated no depth image.
  Earlier text checks caught unnecessary destruction calls on absent
  depth resources. Guarding cleanup restored the expected counts.
- Recovery passed after seven simulated setup failures, three resize
  failures and missing or damaged shaders. Interrupted frame guards
  passed. Synchronization and lifetime checks ran on 82 Vulkan
  instances on Windows x64, RTX 2060 at 96 DPI with no warnings or
  hazards. Earlier 2D scenes, external callers, 173 local links,
  the board and 15 tests passed.

This path supports opaque triangles in window views. The camera
uses a right-handed world, counterclockwise faces, vertical radians
and depth 0 to 1. A new nonempty view keeps window color and starts
with fresh depth. The internal 2D vertex and batch sizes remain unchanged.
