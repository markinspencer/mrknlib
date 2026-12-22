---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-064, T-065, T-066, T-067, T-068, T-078, T-079, T-080, T-081, T-082, T-083]
owner:
question:
reviewer:
---

## Outcome

A developer unfamiliar with the changes can build, inspect, recover and handle input using only public instructions.

## Scope

Have a fresh reviewer start outside the checkout with just the public guide and the compiler. Give them the T-057 tasks without a prepared solution. Include an ordinary pointer loop and a host that owns its SDL events.

## Acceptance checks

- [ ] Build and run the pointer demo, then add a sprite and a renderer label in a path with spaces on both backends. Record commands, lookups, wrong guesses and cleanup. Verify no copied tools, renderer text parsing or second event drain.
- [ ] Break an asset path and abandon a frame after a rejected draw. Recover from the diagnostic and guide alone. Inspect output, input and lifetimes. Repeat with host events. Compare equivalent workloads using T-056.
- [ ] Compare the result with the T-057 attempts. Fix unclear names, duplicated calls, surprising defaults or hidden setup. Repeat the affected tasks without private hints. Record the reviewer's revision, commands, findings and verdict before M12.
- [ ] In a fresh project, extend the pointer into a timed animation using PNG, JPEG, a named color and a default label. Change to a TrueType font. Relocate the package, verify both renderers and explain any required setup.
- [ ] Give the reviewer a misplaced HUD draw without a worked solution. Confirm they can restore it from diagnostics. Repeat the T-057 mixed 3D scene with a 2D label and check the image after discard and retry.
- [ ] Check the R2 rows for frame control, timing, the palette and the default font. Record remaining parts of texture and text loading explicitly. Open rows for later releases stay open.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Pointer checks](../../verification/scenarios/pointer.md) · [Renderers checks](../../verification/scenarios/renderers.md)

## Human input

## Checkpoint

## Progress and verification
