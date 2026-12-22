---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-066]
owner:
question:
reviewer:
---

## Outcome

A caller can move a sprite in units per second, cap the frame rate and show elapsed time and FPS.

## Scope

Cover `SetTargetFPS`, `GetFrameTime`, `GetTime` and `GetFPS` in the [core tracker](../Plans/Parity/Core.md). Keep the loop with the caller. Specify units, first sample, averaging window, cap removal and skipped frames. Separate pacing from renderer diagnostics.

## Acceptance checks

- [ ] Compare elapsed time with a monotonic reference. Feed known intervals through the public timing path in a disposable caller. At 100 units per second, ten 10 ms updates move 10 units. State rounding and tolerances before the run. After a full averaging window of completed 10 ms frames, check that the public value and displayed label both show 100 FPS. Repeat at 20 ms for 50 FPS.
- [ ] Compare an uncapped run with a cap below display refresh on each backend. Record foreground intervals and actual presentation settings. Verify the limit can be cleared and that the implementation avoids a second full wait after a slow frame.
- [ ] Exercise minimize, restore, discard, failed presentation and reopen. Show that the documented time base stays valid and that skipped attempts do not inflate FPS.
- [ ] Run a moving sprite and label outside the checkout. Verify the same final position at two controlled update rates. Retain an uncapped benchmark mode with unchanged timing boundaries.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [Frame lifecycle](../../verification/scenarios/frames.md) · [Benchmark](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
