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

## Messages of the library

A call that opens the window or the sound device, loads or saves something by its
file name, makes a texture, a shader or a sound, or reads a texture or the screen
sends its error as a `.WARNING` and also returns it.

- Your callback gets the same text that the call returns. `set_trace_log_level(.ERROR)`
  hides the messages, and the calls still return their errors.
- Each error appears once, also when one call needs another. A missing picture gives
  one line for `load_texture`, and one line for the model that uses it.
- A file that may be missing, for example a saved game before the first start, gives a
  line too. Ask with `file_exists` from Jai's `File_Utilities` first.
- A frame that cannot be shown gives a line too, once until a frame works again.
- While your callback runs, the library sends it nothing else and the calls only return
  their errors. So the callback can write into a file, also when that fails. If you call
  `trace_log` yourself in there, the callback is called again.

Without a callback these errors go to the error output with Jai's `log_error`, and
have no level in front. Other warnings, for example for a window flag that is not
supported yet, look like the ones above.

All other calls only return their error, for example questions and calls for data in
memory. Log the ones you want:

```jai
image, error := load_image_from_memory("png", bytes);
if error trace_log(.ERROR, "%", error);
```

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
- raylib also logs what works, for example each texture it loads. mrknlib only
  reports problems.
- raylib also logs problems with data in memory, for example in `LoadImageFromMemory`
  and `ImageCrop`. Here these calls only return the error.

See the [checks](../../verification/scenarios/trace.md) for the expected results.
