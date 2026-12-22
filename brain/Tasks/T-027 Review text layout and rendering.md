---
status: Complete
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-026]
owner:
question:
reviewer:
---

## Outcome

A reviewer can reproduce the supported text behavior and its limits.

## Scope

Check metrics, fallback, lifetime and source attribution from a clean checkout.

## Acceptance checks

- [x] Build the example without system fonts. Verify documented font provenance, measured bounds and visible fallback glyphs.
- [x] Draw text before and after a shader change and target switch. Check baseline, color and the surrounding sprites for regressions.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

M5 passed. Text metrics, appearance and lifetime agree on Windows Vulkan. T-028 follows.

## Progress and verification

Three independent reviewers checked fresh exports of
`84a976df5a103a7d09d45b0f8b15ed956397b6d5` against M4
`d51059ae3a09daedcbe3a1e3fccb7b603320bfc3` on Windows x64 build
26200, RTX 2060 driver 32.0.16.1088, Vulkan at 96 DPI. This revision
adds only the review assignment to `7329b48`. All three passed.
The following local verdicts under `verification/runs/T-027/`
record commands, checks and limits.

- m5_layout, `layout/verdict.txt`. The [font reconstruction](../../assets/fonts/README.md)
  matched all 12,275 bytes and the retained notice. All 97 glyphs
  came from the pinned 4,121-glyph source. The CPU checks covered
  74,262 inputs including every Unicode scalar and every two-byte
  sequence. Variable advances, invalid UTF-8, fallback, line endings,
  signed offsets, failed loads and recovery passed. Independent masks
  matched the example and the shader and target images.
- m5_scene, `scene/verdict.txt`. The clean example showed Café,
  é and the expected question mark at four sizes and after restore.
  Removing the bundled BDF caused an error despite installed system
  fonts. The custom shader exchanged red and blue before tinting.
  The baseline stayed at row 30 while the ink changed from RGB
  (244,196,92) to (92,98,244). Returning from the target restored
  the outer effect. Ending it restored the original ink and sprites.
  The following frame rendered normally. Four 92,160-pixel client
  captures and two 14,080-texel target readbacks matched exactly.
  Using the wrong shader changed 1,976 target texels starting at
  (92,4). Rebuilding with the custom shader restored every channel.
- m5_regress, `regress/verdict.txt`. Both [text fixture](../../verification/scenarios/text.md)
  runs matched nine frames each. The single-bit accent change and
  both earlier rounding errors failed as expected. Two fonts used
  128 pages with no uploads on the second frame. All 24,576 RGBA
  texels matched. Queued releases survived their submission fences.
  Earlier scenes matched 39 client BMPs, four target readbacks and
  15 example PNGs. Standalone and external consumers, the task board
  and all 15 tests passed.

### Cost and design

Measurement and drawing share one layout cursor. Drawing checks
page availability before queuing any glyphs and retains draw order
through the existing sprite path. The two passes and linear resource
lookups remain costs. The bundled font uses 54,320 bytes of decoded
glyph records and 34,944 bytes of atlas pixels. Batching reduced
draws from 67 to 34 in the combined scene and from 8 to 4 in the
next frame. The standard sample still submitted 4,968 vertex bytes,
or 6,048 with fallback. These counts do not measure elapsed time.
Carry the geometry and lookup costs into M7. Device coverage here
is limited to Windows Vulkan on the tested system.
