# Trace messages

`trace_log` writes a formatted message with a severity. It needs no window.

| raylib | Jai |
| --- | --- |
| `SetTraceLogLevel(LOG_WARNING)` | `set_trace_level(.WARNING)` |
| `TraceLog(LOG_INFO, "Loaded %i files", count)` | `trace_log(.INFO, "Loaded % files", count)` |
| `SetTraceLogCallback(receive)` | `set_trace_callback(receive)` |
| `SetTraceLogCallback(NULL)` | `set_trace_callback(null)` |
| `TraceLogLevel` | `Trace_Level` |
| `TraceLogCallback` | `Trace_Callback` |

`Trace_Level` holds `ALL`, `TRACE`, `DEBUG`, `INFO`, `WARNING`, `ERROR`,
`FATAL` and `NONE` in raylib's order. The threshold starts at `INFO`.
Messages below it are dropped before any formatting. `ALL` lets every
message through. `NONE` drops every message from `TRACE` to `FATAL`.

By default a message goes to standard output on its own line, such as
`WARNING: Low memory`. A message logged at `ALL` or `NONE` has no label, as
in raylib. Use those two as thresholds.

The format follows `print` in `Basic`. Write a literal percent sign
as `\%`. Pass text from a user or a file as an argument, never as the format.
Messages can have any length. raylib's default output cuts a format longer than
244 bytes.

## Send messages elsewhere

```jai
receive :: (level: Trace_Level, message: string) {
    if level >= .WARNING array_add(*problems, copy_string(message));
}

set_trace_callback(receive);
```

The callback gets the finished text without a label or line ending. raylib
passes the format and its arguments instead. The text is valid only
during the call, so copy it to keep it. The callback replaces the default
output and runs on the thread and in the context of the `trace_log` caller.
Do not call `trace_log` from the callback without a condition that ends
the recursion.

The threshold and callback apply to the whole program and have no lock.
Set them before starting threads.

## Fatal messages

With the default output, a `FATAL` message is written and then ends the
program with exit code 1. Deferred statements do not run. Two cases keep the
program running, as in raylib 6.2.

- With a callback set, `trace_log` returns after the callback. Call `exit(1)`
  in the callback to end the program.
- With the threshold at `NONE`, the message is dropped.

## Library errors

mrknlib reports its own failures through returned error strings. They do not
reach the callback. Forward the ones you want to log.

```jai
texture, error := load_texture("player.png");
if error trace_log(.ERROR, "%", error);
```

[Trace scenario](../../verification/scenarios/trace.md)
