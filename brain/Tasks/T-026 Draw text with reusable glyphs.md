---
status: In progress
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-025]
owner: Text drawing worker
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

Start from verified T-025 main add4d29. In mrkn-r1-a, the drawing
worker owns the text API, shared layout, cached glyphs, lifetime
and module guide on codex/t026-text-api. In mrkn-r1-b, the check
worker owns the text fixture, scenario and verification guide on
codex/t026-text-checks. In mrkn-r1-c, the example worker owns the
public sample and root guide on codex/t026-text-example.
Verify exact placement and fallback, clipped text at two sizes,
warm cache usage, queued releases and restart. Serialize Vulkan
tests. Keep T-025 measurement usable without a window or Vulkan.
Obtain independent reviews of the combined revision.

## Progress and verification
