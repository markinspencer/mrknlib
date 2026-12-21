---
status: Complete
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-018]
owner:
question:
reviewer:
---

## Outcome

A caller can draw, scale, rotate and tint an image or a subregion.

## Scope

Support source rectangles, origin, sampling and alpha blending. Maintain painter order across texture changes.

## Acceptance checks

- [x] Draw distinct atlas cells with nearest sampling. Inspect rotation and tint against a reference without neighboring texels bleeding in.
- [x] Alternate textures while blending overlapping sprites. Compare to ordered single draws and verify compatible consecutive sprites batch.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Sprites and ordering passed at 526b0de. The two-field stats type and the original batching caller remain compatible.

## Progress and verification

The coordinator combined codex/t019-renderer at a55c172,
codex/t019-sprites at 5d38c1e and codex/t019-checks at 5ef1d91.
The [sprite example](../../examples/sprites.jai) draws a full 3 by 2
BMP and a cropped region rotated clockwise with half the red channel.
The [public guide](../../modules/mrknlib/README.md#drawing-sprites)
covers texels, the pivot, tint and invalid input.

All 576,000 pixels matched in the [six-frame check](../../verification/scenarios/sprites.md).
A quarter turn around an offset pivot and an oblique rotation sampled
the central cells without leaking the magenta border. The atlas took
two native draws individually and one batched. The overlapping scene
took seven draws individually and five batched. Only adjacent compatible
draws combined. Both image pairs were byte-identical. Reversing rotation
failed at (40, 5). Reordering translucent layers gave (158, 70, 137)
instead of (137, 70, 143) at (140, 40). These are draw counts and
image comparisons. Timing remains unmeasured.

Releasing the atlas before submission rejected new calls using its ID.
The queued sprite still sampled the original image beside the replacement.
The renderer waited on the draw fence before freeing the original binding,
view and image. An invisible valid sprite added no draw. Closing during
an unfinished frame discarded its work and invalidated old IDs.

An early third field in `Frame_Stats` broke a positional initializer in
the existing batching fixture. The final API keeps both original fields
and the original fixture. See the [Jacket reproduction](../Jai%20toolchain.md#check-callers-before-adding-a-public-field)
and local `verification/runs/T-019/stats/`.

Independent reviewers passed `526b0de75fafe94bbcde21b63acaa77ebfe7cfd8`.
Both recorded commands and evidence under `verification/runs/T-019/`.

- review_sprite_gpu in `native/` checked the six ordered frames and
  example on Windows Vulkan. A separate caller released 33 textures
  before submission and another after submission. All images remained
  valid until the draw completed. The 82-presentation frame suite,
  interrupted frames, earlier textures, camera, input and rectangle
  regressions passed. Validation was clean on the RTX 2060. Device
  failure and memory errors were simulated. Both displays ran at 100%.
- review_sprite_api in `api-review/` independently projected atlas
  polygons and calculated alpha blending. All 2,380,800 pixels across
  both fixture runs and four sample captures matched. The clean external
  consumer, private names, positional stats caller, task check and
  15 tests passed. Each of four deliberately broken shader stages
  failed without stale output. All four hashes returned on rebuild.
