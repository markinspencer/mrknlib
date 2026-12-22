---
status: Ready
priority: High
milestone: M12 External applications
depends_on: [T-063]
owner:
question:
reviewer:
---

## Outcome

Let a caller abandon a drawing frame after an error, report the cause and draw the next frame on the same window.

## Scope

Provide an explicit way to discard unsubmitted work, usable on early returns with Jai cleanup. Describe started, skipped and failed frames. Preserve existing `begin_frame`, `end_frame`, nested-scope error and presentation behavior.

## Acceptance checks

- [ ] Begin a frame. Fail inside a 3D view, then repeat in target and effect scopes. Abandon each frame without presenting partial work. The next frame must start, use default state and show only its own pixels.
- [ ] Discard after drawing to an initialized target. Verify previous contents survive, a fresh unwritten target stays unreadable and resources released during the abandoned frame retire safely. Earlier GPU submissions must still complete.
- [ ] Exercise discard with no frame, after successful submission, after a skipped begin and during resize. Document deterministic outcomes, diagnostic lifetime and statistics. An old cleanup must never submit or cancel a later frame.
- [ ] Run the original error and recovery scenarios on both backends. Show a complete caller with a single cleanup path and no forced shutdown.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Frames checks](../../verification/scenarios/frames.md) · [Targets checks](../../verification/scenarios/targets.md) · [Effects checks](../../verification/scenarios/effects.md) · [Camera3 checks](../../verification/scenarios/camera3.md)

## Human input

## Checkpoint

## Progress and verification
