---
status: Ready
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-024]
owner:
question:
reviewer:
---

## Outcome

A caller can obtain stable metrics before drawing a string.

## Scope

Use a redistributable test font with documented provenance. Define UTF-8 input, baseline, advance, newlines, missing glyphs and the supported layout subset. Defer complex shaping.

## Acceptance checks

- [ ] Compare widths and baseline positions to known glyph metrics for a fixed font and size. Include spaces, a line break and an empty string.
- [ ] Check one supported non-ASCII glyph, one missing glyph and malformed input. Record the defined fallback and ensure the input is consumed safely.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
