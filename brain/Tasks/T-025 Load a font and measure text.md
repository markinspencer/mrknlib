---
status: In progress
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-024]
owner: Font API worker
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

Start from verified M4 main d51059a. In mrkn-r1-a, the API worker
owns the public module, UTF-8 layout, example and guides on
codex/t025-font-api. In mrkn-r1-c, the file worker owns the private
decoder and a redistributable font with its provenance on
codex/t025-font-file. In mrkn-r1-b, the verification worker owns the
independent metric fixture and scenario on codex/t025-font-checks.
Agree on the supported format, baseline, scale and fallback rules.
Check known metrics, invalid input and lifetime from clean exports
before independent review. Leave drawing and caching for T-026.

## Progress and verification
