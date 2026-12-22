---
status: Ready
priority: Normal
milestone: M12 External applications
depends_on: [T-063]
owner:
question:
reviewer:
---

## Outcome

Retrieve the cause of a failed sprite draw at the call site, as callers already do for mesh and text draws.

## Scope

Offer a checked sprite form returning success and a diagnostic together. Keep the Boolean `draw_sprite` form and `draw_sprite_error()` behavior intact. Share validation and batching. Avoid introducing checked copies of unrelated functions.

## Acceptance checks

- [ ] Compile existing inferred, named and positional sprite calls without edits. Draw a valid atlas region through both forms. Compare pixels, order and native batches on each backend.
- [ ] Use a stale texture, an invalid region and an active render target. The checked call must return a useful cause immediately. No part of a rejected draw may appear or split adjacent compatible draws.
- [ ] Show a caller that propagates the error without a second lookup. Verify message lifetime across another draw and temporary storage reset as documented. Preserve legacy clearing rules and the effect of text drawing on the previous sprite error.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Sprites checks](../../verification/scenarios/sprites.md) · [Targets checks](../../verification/scenarios/targets.md) · [Text checks](../../verification/scenarios/text.md)

## Human input

## Checkpoint

## Progress and verification
