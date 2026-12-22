---
status: Complete
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-039]
owner:
question:
reviewer:
---

## Outcome

Existing 2D consumers work on either Windows backend through the same public API.

## Scope

Map geometry uploads, descriptors, shaders, textures, targets, fonts and draw batching to Direct3D 12. Preserve logical coordinates and color conventions.

## Acceptance checks

- [x] Run M1 through M5 fixtures on both Windows backends. Compare positions, ordering, alpha, text, target orientation and native draw counts.
- [x] Inspect a forced batch split and target resize under pending work. Require safe retirement, no validation defects and useful shader errors.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Drawing, stress checks and three independent reviews passed on 73f7c08.

## Progress and verification

### Windows 2D drawing

The Direct3D 12 port uses the same ordered draw data and public
calls as Vulkan. DXIL vertex shaders invert Y. The renderer
checks the ordinary and effect modules when creating a pipeline.
Queued texture IDs survive release until the frame uses them.
The renderer reuses upload storage and descriptors after the
queue fence completes. Native objects stay private to the file.

dx_draw (be67218), dx_images (0e33d32) and dx_2d_tests (19ab2da)
verified the combined renderer blob
`3a049f7dbdfbde0fea88ad662fe848f9d34d0d61`. A simulated device
removal during target allocation first left the old device
active. After the fix the renderer retired it, rejected the
stale draw and accepted a new upload with bytes 7, 99, 26, 63.
A failure creating a view without device loss kept the old
target and its pixels. Worker commands and logs are under
`verification/runs/T-040/` in draw, images and checks.

### Independent review

Compared `73f7c086adb654f08372734834b4daeeef3f5650`
with `1bcc499d000f40cad1b192042cf8d6b06e5f9323`. Repeat the
[Windows renderer checks](../../verification/scenarios/renderers.md)
and [2D comparison](../../verification/scenarios/drawing.md) on the
same desktop with each renderer. Local review records are under
`verification/runs/T-040/`.

- review_2d_frames, `native/verdict.txt`, PASS. The paired
  fixtures on Windows x64 and the RTX 2060 matched all 3,900,800
  RGB pixels across 48 captures and 192 RGBA texels in four
  target readbacks per backend. Input, resize and restore,
  transforms, camera picks, shape edges, atlas sampling,
  transparency, ordering, target orientation, custom effects,
  glyph cache reuse and text clipping matched expectations.
  Both APIs recorded 1,446 native draws in 108 frames. The
  1,000 rectangles took one draw. At capacity two, five
  rectangles used 12, 12 and 6 vertices. Traced and ordinary
  builds agreed. Missing effects and swapped DXIL stages named
  the files and rebuild command. Recovery restored the images.
- review_2d_ownership, `offline/verdict.txt`, PASS. Typed and
  inferred procedure values, positional literals, 35 private
  name probes, 229 Windows SDK layout and method checks, clean
  external imports, shader diagnostics and an independent
  comparison of peer output passed. The 12 Vulkan build outputs
  retained their hashes. The single allocator waits on a fence.
  Drawing scans texture slots and rebuilds bindings per frame.
  No frame rate gain is assumed.
- review_2d_lifetime, `lifetime/verdict.txt`, PASS. All 60
  independent output pairs and the 52 peer artifacts matched.
  Both backends retained queued and submitted targets until
  submissions 5 and 9 completed. The old handles failed.
  Transfer, signal and wait faults recovered. All 50 Direct3D
  shutdown records had completed fences and zero device references.

The task checker and 15 workspace tests passed. Vulkan validation
covered synchronization and object lifetime without findings.
Windows reported `0x887A002D` when asked for the optional
Direct3D debug layer. Available diagnostics, command traces and
pixel checks passed. No live Direct3D debug-layer result, real
device removal, physical keyboard input or other display scale
was tested. The interaction checks used window events and
addressed SDL input at 100% scale.
