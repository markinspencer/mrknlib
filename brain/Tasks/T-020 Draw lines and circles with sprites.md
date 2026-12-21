---
status: Complete
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-019]
owner:
question:
reviewer:
---

## Outcome

A user can combine common solid shapes with textured drawing.

## Scope

Add lines and circles beside rectangles, with documented stroke, fill and degenerate cases. Reuse the drawing path where useful.

## Acceptance checks

- [x] Inspect a known grid of outlines and fills at two camera scales. Verify thickness, clipping and a defined zero-radius result.
- [x] Interleave shapes with textured geometry in a test fixture. Verify that changes in drawing state preserve visible order.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The integrated line and circle API passed both reviews at 4dc2dc8.

## Progress and verification

The [example](../../examples/shapes.jai) connects four stops with flat-ended
lines. Each stop uses a filled circle and an inward outline. Rebuild the
solid shaders with `powershell.exe -NoProfile -File tools/build-shaders.ps1`.
An old rectangle shader fills the entire quad.

The [shape scenario](../../verification/scenarios/shapes.md) checked six
400 by 240 images on Windows Vulkan. Both grids and the mixed scene
matched all 576,000 expected pixels. The unbatched and batched images
were byte-identical. Each grid combined six lines and seven circles in
one draw. Interleaving translucent sprites, a disk, a line, a ring and
rectangles took five draws instead of eight. A zero-radius circle between
two sprite halves added no geometry and left their batch intact.

Three deliberate errors in disposable copies failed at the expected
locations. Widening a line changed (120, 74). Shortening a segment lost
the clipped orange line at (298, 73). Moving the line under the disk
changed (116, 96) from RGB (126, 87, 138) to (105, 109, 129).

Two precision checks failed during development.

- At 397 by 245, a rounded reciprocal moved the right edge of the ring.
  Mapping equal logical and drawable dimensions at exactly one unit per
  pixel fixed the [edge check](../../verification/scenarios/shaders.md#check-exact-circle-edges).
- A disk of radius 0.000001 centered at (240.5, 90.5) had rounded bounds
  of zero width. Checking against viewport edges kept pixel (240, 90)
  yellow and left its neighbor unchanged. See `api/proof.md` and
  `api/edge.jai` under local `verification/runs/T-020/`.

Independent reviewers passed `4dc2dc8d98c327f242bc3f042d1a746b47f65d6c`.
Commands and results are under local `verification/runs/T-020/`.

- review_shapes_gpu recorded the six frames and native counts in
  `native/verdict.txt`. A separate caller clipped shapes on all four
  sides and released two textures before submission. All three 371 by
  263 images matched with draw counts 9, 5 and 4. Restart, missing and
  corrupt shader recovery, resize during a frame and earlier graphics
  checks passed. Validation was clean across 56 Vulkan instances on
  the RTX 2060. Display scale was 100%. The background keyboard check
  used events addressed to the sample.
- review_shapes_api independently recomputed coverage and blend colors
  in `api-review/pixels.log`. The three deliberate faults changed 64,
  1,020 and 7,920 pixels. Earlier callers and the positional two-field
  `Frame_Stats` still worked. Private members stayed hidden. All four
  shader stages failed safely when broken and rebuilt with matching
  hashes. The board, all 15 tests and 96 local links passed. See
  `api-review/verdict.txt`.
