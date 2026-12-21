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

## Input

Call `poll_events()` once at the start of each frame. Queries return copies
of the same snapshot until you poll again or close the window.

| Call | Result |
| --- | --- |
| `key_state(.ESCAPE)` | The `Button_State` for a physical key. Names use US keyboard positions. |
| `mouse_button_state(.LEFT)` | The `Button_State` for a mouse button. |
| `pointer_position()` | Two `float32` coordinates in logical window units. |

See [Key and Mouse_Button](input.jai) for the supported names. Check
`key_state(.ESCAPE).pressed` to exit on a press. Escape alone leaves the
window open. A click can change a color on `mouse_button_state(.LEFT).pressed`.

- `pressed` records a transition from up to down during this poll.
- `held` is true if the key or button is down at the end of the poll.
- `released` records a transition from down to up during this poll.

A tap within one poll sets both `pressed` and `released`. Repeated key events
leave the state unchanged. Losing focus releases every held key and button.

The last motion or mouse button event sets the pointer position. The origin
is the top left of the client area. X increases to the right and Y increases
downward. The position starts at `0, 0`. Closing the window clears all
input, including the pointer position.

See the [input checks](../../verification/scenarios/input.md) for a complete fixture.

## Closing the window

After a close request, the window remains open. The caller uses
`close_window()` to destroy the window and release SDL video. Calling it
again has no effect. Other active SDL subsystems stay initialized.

The [window checks](../../verification/scenarios/window.md) cover startup,
resize, minimize, restore, close, and reopen.
