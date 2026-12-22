---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-064]
owner:
question:
reviewer:
---

## Outcome

A caller can draw a readable label and a colored shape without supplying font files or writing channel values.

## Scope

Provide the 26 named colors and a redistributable built-in font. Cover `GetFontDefault` and the common default text path. Specify metrics, fallback, explicit overrides and who owns the default font. Keep explicit BDF fonts working.

## Acceptance checks

- [ ] Build an external caller with no application font assets. Draw and measure a label without a font argument. Verify a known glyph mask, advance, baseline, alignment and missing-character behavior on both renderers.
- [ ] Check every [palette value](../Plans/Parity/Support.md#named-colors) against the pinned reference. Verify that transparent blank leaves the background intact and that white and ray white give distinct pixels.
- [ ] Combine explicit BDF text and default text in one frame. Repeat after resize and window recreation. A caller must not accidentally free the shared default or leak a stale handle.
- [ ] Compare the short drawing example with the earlier first-use trial. Include a clean build and show how to override the default without changing the loop.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [Measurement](../../verification/scenarios/measure.md) · [Text](../../verification/scenarios/text.md) · [External caller](../../verification/scenarios/first-use.md)

## Human input

## Checkpoint

## Progress and verification
