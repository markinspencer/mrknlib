# Frame timing

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "Timing");
    defer close_window();
    set_target_fps(60);
    x: float32;
    while !window_should_close() {
        x += 120 * get_frame_time();
        begin_drawing();
        clear_background(RAYWHITE);
        draw_circle(.{x, 200}, 20, MAROON);
        draw_fps(10, 10);
        end_drawing();
        reset_temporary_storage();
    }
}
```

| Call | Result |
| --- | --- |
| `set_target_fps(fps)` | `end_drawing` waits so that at most `fps` frames appear each second. Zero or a negative number turns the wait off. Call it with a window open. |
| `get_frame_time()` | Seconds the last frame took, with drawing and waiting, as a `float32`. |
| `get_fps()` | Frames shown per second, averaged over the last ten. Zero until it can measure. |
| `get_time()` | Seconds on the clock of Jai's `Basic` module, as a `float64`. |
| `wait_time(seconds)` | Pauses the program. |

`end_drawing` shows the frame, waits for the frame limit, sets the frame time
and reads the events. To do these steps yourself, see [other frame
loops](frames.md#control-every-step-yourself). The first frame also contains the time since
`init_window`, so loading files before the loop makes it long.

`get_time` is the same procedure as `seconds_since_init` in `Basic`. It counts
from the first call in the program. `init_window` makes that call, so the
clock runs at the latest from the first window. It keeps running when a
window closes or another one opens.

## Long times

A `float32` holds about seven digits. That is enough for one frame. A sum of many
frames gets inaccurate after some hours, so keep it in a `float64`. For the time since
the window opened, subtract two readings of `get_time`:

```jai
init_window(800, 450, "Timing");
opened := get_time();
played: float64;
while !window_should_close() {
    if !is_key_down(.P) played += get_frame_time();
    since_opened := get_time() - opened;
    begin_drawing();
    clear_background(RAYWHITE);
    draw_text(tprint("% of % seconds", cast(s64) played, cast(s64) since_opened), 20, 20, 20, DARKBLUE);
    end_drawing();
    reset_temporary_storage();
}
close_window();
```

This counts the seconds in which P is not held down.

## Pauses and windows

While the window is minimized, `end_drawing` waits until something happens.
Set `.WINDOW_ALWAYS_RUN` before `init_window` to go on without the wait. The
pause is not part of the next frame time. The pause while the player drags the
window [is part of it](windows.md#size-and-place).

Each window has its own frame times. They start again when a window opens, and
the frame limit is off then. Without a window, `get_frame_time` and `get_fps`
return zero.

The window also waits for the monitor. `clear_window_state(.VSYNC_HINT)` turns
[that wait](windows.md#run-faster-than-the-monitor) off. The frame limit works with and without it.

When 2 milliseconds or less of a frame are left, the frame limit keeps one processor core
busy until the next frame. A sleep would last too long. With a limit above 500 frames per
second every wait is that short. The wait for the monitor can avoid it: with a limit above
the rate of the monitor, nothing is left for the limit to wait. raylib keeps the core busy
above about 950 frames per second. Below that it sleeps, and a frame can then take up to a
millisecond too long.

Programs with [`draw_frame` or `begin_frame`](frames.md) use the same limit
and the same frame times. Leave the limit off when you measure speed.

[Timed sprite example](../../examples/external/timing/main.jai) ·
[Windows timing scenario](../../verification/scenarios/timing.md)
