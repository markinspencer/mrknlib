---
status: Ready
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-025]
owner:
question:
reviewer:
---

## Outcome

The measured text can be drawn alongside shapes and sprites.

## Scope

Cache glyph images, draw text with documented alignment and tint, and own font resources through queued frames.

## Acceptance checks

- [ ] Overlay measured bounds on a multiline sample. Inspect baseline, glyph positions and clipping at two sizes using the same fixture as measurement.
- [ ] Draw a repeated string over many frames. Verify stable cache use after warm-up and correct fallback as new glyphs arrive.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
