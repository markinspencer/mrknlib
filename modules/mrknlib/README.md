# Window lifecycle

The Windows module supports one resizable, Vulkan-capable window with high
pixel density where available. Your program owns the loop and calls all
window procedures on the main thread. While open, mrknlib owns SDL video
and consumes the SDL event queue.

## Opening the window

`open_window(title: string, width: s32, height: s32) -> bool, string`
takes positive dimensions in logical window units. The UTF-8 title cannot
contain null bytes. Its storage need only last until the call returns.

Success returns `true, ""`. Failure returns `false` and a diagnostic that
remains valid until you reset temporary storage. A failed open cleans up
its own resources. A second open or an existing SDL video session causes
an error and leaves the original session intact.

## Events and dimensions

| Call | Result |
| --- | --- |
| `poll_events()` | Processes pending events. The loop keeps calling it while minimized. |
| `window_should_close() -> bool` | Returns true after a close or quit request, or when no window is open. |
| `window_size() -> s32, s32` | Returns the client width and height in logical window units. |
| `drawable_size() -> s32, s32` | Returns the width and height in pixels. A minimized window reports `0, 0`. |

Both size queries return `0, 0` if the window is closed or the query fails.

## Closing the window

After a close request, the window remains open. The caller uses
`close_window()` to destroy the window and release SDL video. Calling it
again has no effect. Other active SDL subsystems stay initialized.

The [window checks](../../verification/scenarios/window.md) cover startup,
resize, minimize, restore, close, and reopen.
