---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-083]
owner:
question:
reviewer:
---

## Outcome

Let a caller abandon a drawing frame after an error, report the cause and draw the next frame on the same window.

## Scope

Design one clear frame lifetime that works with Jai early returns. Make a skipped frame distinct from failure. A started frame must be presented or discarded exactly once. Show how to propagate the original cause and recover from a mismatched scope.

## Acceptance checks

- [ ] Begin a frame. Fail inside a 3D view, then repeat in target and effect scopes. Abandon each frame without presenting partial work. The next frame must start, use default state and show only its own pixels.
- [ ] Discard after drawing to an initialized target. Verify previous contents survive, a fresh unwritten target stays unreadable and resources released during the abandoned frame retire safely. Earlier GPU submissions must still complete.
- [ ] Exercise discard with no frame, after successful submission, after a skipped begin and during resize. Document deterministic outcomes, diagnostic lifetime and statistics. An old cleanup must never submit or cancel a later frame.
- [ ] Run the migrated error and recovery scenarios on both backends. Compare the simple loop and a caller with multiple early exits. Require one cleanup path, no forced shutdown and no per-scope recovery boilerplate.
- [ ] Have a new caller distinguish ready, skipped and failed frames from the public contract alone. Test the [frame owner trial](../../verification/scenarios/first-use.md#try-the-proposed-calls-for-t-058). Expose the distinction without asking callers to infer success from an undocumented ID.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Frames checks](../../verification/scenarios/frames.md) · [Targets checks](../../verification/scenarios/targets.md) · [Effects checks](../../verification/scenarios/effects.md) · [Camera3 checks](../../verification/scenarios/camera3.md)

## Human input

## Checkpoint

## Progress and verification
