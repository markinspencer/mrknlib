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
`close_window()` to wait for GPU work, release the renderer, destroy the
window and release SDL video. Calling it again has no effect. Other
active SDL subsystems stay initialized.

If a driver error prevents the renderer from confirming that work has
finished, `close_window()` logs a diagnostic and keeps the window alive.
In that case `renderer_info()` still reports the active swapchain.
Call `close_window()` again to retry. Drawing a new frame also retries
cleanup before restarting the renderer.

If Vulkan reports device loss while drawing, `present_clear()` returns
a diagnostic. If the shutdown wait reports device loss, `close_window()`
logs the error and releases the lost device and the window.

The [window checks](../../verification/scenarios/window.md) cover startup,
resize, minimize, restore, close, and reopen.

## Clearing and presenting a frame

`present_clear(color: Color) -> bool, string` draws one frame in an open
window. Call it on the main thread after `poll_events()`. The first drawable
frame creates the Vulkan renderer. Programs that only use window functions
can build without the Vulkan import library.

| Result | Meaning |
| --- | --- |
| `true, ""` | Vulkan accepted the frame for presentation. |
| `false, ""` | The renderer skipped the frame. Keep polling and try again on the next frame. |
| `false` with a diagnostic | The window is closed or rendering failed. You can retry a rendering failure on the same window. |

A minimized window or a drawable with either dimension zero skips drawing.
On resize, the renderer waits for the previous frame and replaces the
swapchain at the current pixel size. If the swapchain becomes out of date
during a frame, the renderer retries once. A second invalidation skips the
frame. A suboptimal swapchain can present the current frame. The renderer
replaces it before the next draw.

Each channel is a byte. The renderer stores the RGBA values in an 8-bit
UNORM attachment. The window is opaque, so alpha does not affect the
displayed RGB. The renderer needs a graphics queue that can present to the
window and a surface that supports BGRA or RGBA UNORM in the sRGB color space.

The renderer waits for the fences of each pending image acquisition,
submission, and presentation before it reuses or releases frame resources.
Presentation fences require Vulkan 1.1 or later,
`VK_KHR_swapchain`, `VK_KHR_get_surface_capabilities2`, and the
`swapchainMaintenance1` feature. The driver must provide either
`VK_KHR_surface_maintenance1` with `VK_KHR_swapchain_maintenance1` or
`VK_EXT_surface_maintenance1` with `VK_EXT_swapchain_maintenance1`.

`renderer_info() -> string` returns the backend, device name, format and
pixel dimensions of the active swapchain. It returns an empty string when
there is no swapchain. Diagnostics and renderer information remain valid
until the caller resets temporary storage. You can reset that storage
between frames. The renderer keeps its image records in the default
allocator for the lifetime of each swapchain.

See the [Vulkan clear checks](../../verification/scenarios/clear.md) for
setup, pixel checks and surface failure recovery.
