---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-058]
owner:
question:
reviewer:
---

## Outcome

Retrieve the cause of a failed sprite draw at the call site, as callers already do for mesh and text draws.

## Scope

Return success and a diagnostic directly from `draw_sprite`, consistent with fallible mesh and text draws. Migrate all repository callers. Delete `draw_sprite_error()` and the shared last-error state it needs. Keep one sprite call.

## Acceptance checks

- [ ] Draw a sprite with only a texture and position. Add an atlas region, pivot, scale, rotation and tint using named arguments. Compare pixels, order and native batches with the matched reference on each backend.
- [ ] Use a stale texture, an invalid region and an active render target. The draw must report the problem and how to correct it immediately. No part of a rejected draw may appear or split adjacent compatible draws.
- [ ] Propagate a failure without a second lookup. Verify another sprite or text draw cannot overwrite its cause during the documented lifetime. Show how to retain the message across a temporary storage reset. Check current examples and tests use the same error convention.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Sprites checks](../../verification/scenarios/sprites.md) · [Targets checks](../../verification/scenarios/targets.md) · [Text checks](../../verification/scenarios/text.md)

## Human input

## Checkpoint

## Progress and verification
