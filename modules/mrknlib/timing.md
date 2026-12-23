# Frame timing

Timing belongs to the current window. A successful `open_window` or
`open_window_for_host_events` starts a fresh clock and leaves the frame
limit off. A successful close clears the clock, FPS history, and frame
limit. The three timing queries return zero without an open window.

| Call | Result |
| --- | --- |
| `elapsed_time() -> float64` | Monotonic seconds since the current window opened. Time advances during minimized, idle, and skipped periods. |
| `frame_time() -> float64` | Seconds between the two most recent `.READY` returns from `begin_frame`. Before and during the first ready frame, the result is zero. |
| `fps() -> s32` | Completed presentation intervals per second, rounded to the nearest integer with half ties rounded up. |
| `set_target_fps(fps: s32)` | A positive value limits successful frames. A zero or negative value clears the limit. Call it with a window open. |

Read `frame_time()` inside the [`draw_frame` block](frames.md) or after
an explicit `begin_frame` returns `.READY`. Update animation before
drawing. Before `begin_frame`, the query still returns
the last ready frame's delta. A skipped or rejected begin preserves that
delta. Cancelling a ready frame or failing to present it also preserves
its delta. The next ready frame measures from the prior ready frame and
includes any skipped attempts or time spent minimized.

FPS uses the latest ten intervals between successful `end_frame` calls.
It uses the available intervals while the window warms up and returns zero
until it can measure a positive span. The sample is taken at the end of
the call after any pacing wait. Cancelled, discarded, skipped, and failed
presentations leave the FPS value at the last completed sample. The next
successful presentation includes the intervening time in its interval.
The renderer and display can present more slowly than the target limit.

The frame limit uses the time from the ready frame through rendering
and presentation. On success, `end_frame` waits out any remaining
time in the frame period. A frame that already took the full period
returns without a pacing wait. Skipped and failed attempts return
without a pacing wait. Leave the limit off for uncapped benchmarks.

Move a sprite in units per second by adding `speed * frame_time()`
to its position once per ready frame. The timed sprite example draws
the result and displays elapsed time and FPS.
[Timed sprite example](../../examples/external/timing/main.jai) · [Windows timing scenario](../../verification/scenarios/timing.md)
