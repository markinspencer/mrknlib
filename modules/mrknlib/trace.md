# Log messages

`trace_log` writes a message with a level, for example a warning. It needs no
window.

```jai
#import "mrknlib";

main :: () {
    trace_log(.INFO, "Loaded % files", 3);
    set_trace_log_level(.WARNING);
    trace_log(.INFO, "Nobody sees this");
    trace_log(.WARNING, "Only % lives left", 1);
}
```

This prints:

```text
INFO: Loaded 3 files
WARNING: Only 1 lives left
```

| Call | What it does |
| --- | --- |
| `trace_log(level, format, ...)` | Writes a message. `%` stands for the next value, as in `print`. |
| `set_trace_log_level(level)` | Drops every message below this level. It starts at `.INFO`. |
| `set_trace_log_callback(callback)` | Gives each message to your own procedure. `null` goes back to the normal output. |

The levels are `.TRACE`, `.DEBUG`, `.INFO`, `.WARNING`, `.ERROR` and `.FATAL`. Use
`.ALL` and `.NONE` with `set_trace_log_level` to see everything or nothing.

**A `.FATAL` message ends the program** with exit code 1. The program goes on when
the level is `.NONE` or when you have set a callback.

## Send messages somewhere else

```jai
#import "Basic";
#import "mrknlib";

show_problem :: (level: TraceLogLevel, message: string) {
    if level >= .WARNING print("Problem: %\n", message);
}

main :: () {
    set_trace_log_callback(show_problem);
    trace_log(.ERROR, "Could not open %", "level.dat");
}
```

The message is ready to print and has no level in front. Copy it if you want to
keep it, because it is gone after the call.

mrknlib returns its errors, so you can log the ones you want:

```jai
texture, error := load_texture("player.png");
if error trace_log(.ERROR, "%", error);
```

The library does not send errors through `trace_log` by itself. Calls that open
the window or the sound device, load a texture, a font or a sound, or read a
texture or the screen also print their error with Jai's `log_error`. Your level
and your callback do not change that. Only warnings come through `trace_log`, for
example for a window flag that is not supported yet.

With Direct3D 12 some calls are refused, such as `begin_scissor_mode`. The first
refusal of each call while a window is open gives a warning, once per window. So
you see why something is missing even if your program ignores the results.
`end_scissor_mode` and `end_blend_mode` give none, because their begin call did.
A repeated texture gives one warning of its own, whichever call draws it. So does
a render texture without `clear_background`.

## Differences from raylib

- The format uses `%` for every value. Write a percent sign as `\%`.
- The callback gets the finished message. raylib passes the format and the
  values.
- raylib logs its own work, for example each texture it loads.

See the [checks](../../verification/scenarios/trace.md) for the expected results.
