---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-080]
owner:
question:
reviewer:
---

## Outcome

A developer can choose a TrueType file and size for a label and predict its layout before drawing.

## Scope

Add the first file-based TrueType path alongside BDF and the default font. Define size units, supported glyphs, fallback, metrics, ownership, rasterizer versions and fixture provenance. R5 covers the full text API.

## Acceptance checks

- [ ] Use a redistributable fixed font and two sizes. Check advances, line height, bearings and baseline against an independent reference. Include a space, a supported non-ASCII glyph and a missing character.
- [ ] Inspect both rendered labels against predeclared mask or coverage tolerances on Vulkan and Direct3D 12. Verify clipping, repeated use and alignment with the measured bounds.
- [ ] Try a damaged font, a missing file and an invalid size. Each must report the cause without breaking the existing default or BDF font. Correct the input and redraw in the same window.
- [ ] Release a font after queueing its text. Confirm the submitted pixels survive and a later use of the stale handle fails. Record the remaining [text gaps](../Plans/Parity/Text.md).

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [Measurement](../../verification/scenarios/measure.md) · [Text](../../verification/scenarios/text.md)

## Human input

## Checkpoint

## Progress and verification
