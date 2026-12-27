# Frame timing

```jai
#import "mrknlib";

init_window(800, 450, "Timing");
set_target_fps(60);
x: float32;
while !window_should_close() {
    x += 120 * get_frame_time();
    begin_drawing();
    clear_background(RAYWHITE);
    draw_circle(.{x, 200}, 20, MAROON);
    draw_fps(10, 10);
    end_drawing();
}
close_window();
```

| Call | Result |
| --- | --- |
| `set_target_fps(fps)` | `end_drawing` waits so that at most `fps` frames appear each second. Zero or a negative number turns the wait off. Call it with a window open. |
| `get_frame_time()` | Seconds the last frame took, with drawing and waiting. |
| `get_fps()` | Frames shown per second, averaged over the last ten. Zero until it can measure. |
| `get_time()` | Seconds on the clock of Jai's `Basic` module. |
| `wait_time(seconds)` | Pauses the program. |

`end_drawing` shows the frame, waits for the frame limit, sets the frame time
and reads the events. The first frame also contains the time since
`init_window`, so loading files before the loop makes it long.

`get_time` is the same procedure as `seconds_since_init` in `Basic`. It counts
from the first call in the program. `init_window` makes that call, so the
clock runs at the latest from the first window. It keeps running when a
window closes or another one opens.

While the window is minimized, `end_drawing` waits until something happens.
Set `.WINDOW_ALWAYS_RUN` before `init_window` to go on without the wait. The
pause is not part of the next frame time. The pause while the player drags the
window [is part of it](windows.md#size-and-place).

Each window has its own frame times. They start again when a window opens, and
the frame limit is off then. Without a window, `get_frame_time` and `get_fps`
return zero.

Programs with [`draw_frame` or `begin_frame`](frames.md) use the same limit
and the same frame times. Leave the limit off when you measure speed.

[Timed sprite example](../../examples/external/timing/main.jai) ·
[Windows timing scenario](../../verification/scenarios/timing.md)
