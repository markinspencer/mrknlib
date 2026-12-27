# mrknlib for Windows

The Windows module supports one resizable window with high
pixel density where available. Your program owns the loop and calls all
window procedures on the main thread. With the default settings, mrknlib
owns SDL video and drains the event queue. Applications with an SDL loop
can use [host-managed events](events.md). [Text measurement](#measuring-text),
[2D transforms](#2d-transforms), the [2D camera](#2d-camera),
[static OBJ loading](#static-obj-models), and [optional audio](#optional-audio)
work without an open window. So do the math, file and image calls in the
[separate guides](#guides).

## Guides

| Topic | Guides |
| --- | --- |
| Window and loop | [Frame loops](frames.md), [timing](timing.md), [host events](events.md), [waiting](wait.md) |
| Input | [Keyboard, mouse and clipboard](input.md), [gamepads](gamepads.md), [touch and gestures](gestures.md), [recording and playback](recording.md) |
| Math | [Vectors and scalars](vectors.md), [matrices and quaternions](matrices.md), [cameras and picking](cameras.md) |
| 2D geometry | [Rectangles and collisions](collisions.md), [splines](splines.md) |
| Images and color | [Images in memory](pixels.md), [image files](image-files.md), [generating and editing](image-editing.md), [painting](image-painting.md), [colors](colors.md), [textures from files](images.md) |
| Text and lighting | [Fonts](fonts.md), [directional light](lighting.md) |
| Files and data | [File contents](files.md), [paths and directories](paths.md), [compression and checksums](codecs.md) |
| Utilities | [Random values](random.md), [trace messages](trace.md) |

## Update existing callers for Release 3

- [Camera2](cameras.md#update-positional-literals) gained `rotation` and
  `offset`. Name the fields in old two-value literals and rebuild callers.
- [Key](input.md#update-a-complete-key-switch) gained 38 names. Update
  `if #complete` switches or handle only the keys your program uses.
- [Rectangle](collisions.md#rectangle) now names a type in mrknlib. If
  you also import Jacket's `Windows` module, qualify one of the imports.

## Choose a renderer

Vulkan is the default. Both Windows renderers support 2D drawing,
textures, render targets, effects, text and [3D drawing](#3d-camera).
To select a renderer, put the choice after Jacket's single dash.

```powershell
jaic verification/fixtures/clear.jai -import_dir modules -exe build/clear.exe - mrkn_backend=vulkan
jaic verification/fixtures/clear.jai -import_dir modules -exe build/clear-d3d12.exe - mrkn_backend=d3d12
```

Use one lowercase `mrkn_backend` option. The module reserves build arguments
starting with `mrkn_` and rejects unknown or repeated options. Your executable
uses only the selected renderer. A failed startup returns a diagnostic and
leaves the choice unchanged. Read `renderer_info().backend` for the
build's selection as `.VULKAN` or `.D3D12`. See [renderer information](#renderer-information)
for the live swapchain details.

Both renderers can [clear a window](#clearing-and-presenting-a-frame)
without shader files. To draw geometry, [build the shaders](../../shaders/README.md)
for the same backend. The executable directory determines the shader paths.
Vulkan uses its `shaders` subdirectory. Direct3D 12 uses `dxil`. Each
subdirectory contains its own `defaults.sha256`, `effects.sha256`,
`lighting.sha256` and `filtering.sha256`. The last two cover directional
mesh lighting and smooth mesh sampling.
A missing, stale or wrong-format input makes `end_frame(owner)` report the backend
and file.

Older builds looked for `build/shaders` or `build/dxil` under the working
directory. To upgrade, rerun the package build or run `build-shaders.ps1`
for the selected backend with `-OutputDirectory` set to the executable
directory. The Vulkan rebuild generates the `defaults.sha256` manifest
required for ordinary drawing.

See the [renderer checks](../../verification/scenarios/renderers.md)
to compare both builds and inspect startup errors, pixels and shutdown.

## Locate packaged assets

`package_asset_path(name: string, explicit_path: string = "") -> string, string`
resolves an asset name under `assets` beside the running executable. Pass a
file name or a nested relative name such as `"images/tile.bmp"`. The packaged
path and any diagnostic stay valid until the next temporary storage reset.
Copy the string if you need to retain it across resets. The helper resolves the
location without opening the file or changing the working directory.

A nonempty explicit path wins and is returned unchanged, with its original
storage lifetime. The asset loader interprets a relative explicit path from
the current working directory. Pass an absolute path for an override independent
of that directory. A failed load reports the attempted path and does not look
in other folders.

```jai
path, error := mrknlib.package_asset_path("tile.bmp", explicit_image_path);
if error return error;
tile: mrknlib.Texture;
tile, error = mrknlib.load_texture(path);
if error return error;
```

The [standalone scene](../../examples/external/scene/main.jai) uses packaged
paths for its texture and font and accepts an optional image path.
[Signal Ridge](../../examples/external/ridge/README.md) loads a JPEG and PNG
from a relocatable package and generates its own mipmapped texture.

## Opening the window

`open_window(title: string, width: s32, height: s32) -> bool, string`
takes positive dimensions in logical window units. The UTF-8 title cannot
contain null bytes. Its storage need only last until the call returns.

Success returns `true, ""`. Failure returns `false` and a diagnostic that
remains valid until you reset temporary storage. A failed open cleans up
its own resources. `open_window()` reports an error if a mrknlib window or
SDL video session is already open.

Use `open_window_for_host_events()` if the host owns its SDL event loop.
It takes a video reference for the mrknlib window, including when SDL video
is already active. Only the host drains the queue in this mode. Both
`draw_frame()` and explicit frames can draw to the window. Close the
window before releasing the host's SDL subsystems. Follow the
[host event guide](events.md) for a runnable example, polling and SDL lifetime.

## Events and dimensions

| Call | Result |
| --- | --- |
| `poll_events()` | Processes pending events for an explicit loop using `open_window()`, including while minimized. |
| `window_should_close() -> bool` | Returns true after a close or quit request, or when no window is open. |
| `window_size() -> s32, s32` | Returns the client width and height in logical window units. |
| `drawable_size() -> s32, s32` | Returns the width and height in pixels. A minimized window reports `0, 0`. |

Both size queries return `0, 0` if the window is closed or the query fails.

## Input

With `open_window()` and `draw_frame()`, the scoped call polls once before
running the drawing block. Let it be the only poll for the iteration so
pressed and released edges remain visible inside the block. With an
explicit `begin_frame()` loop, call `poll_events()` once at the start of each
iteration, before reading input or drawing. See the [frame guide](frames.md)
for both forms.

After `open_window_for_host_events()`, the host reads SDL events and calls
`sdl_events.begin_poll()`, `sdl_events.forward_event()` for each event, and
`sdl_events.end_poll()` to finish the update. `draw_frame()` needs that
completed poll and never reads the queue itself. Queries return copies of
the same snapshot until the next poll or window close, across any number of
draws. Apply `press_count` once per poll, outside the drawing block.

| Call | Result |
| --- | --- |
| `key_state(.ESCAPE)` | The `Button_State` for a physical key. Names use US keyboard positions. |
| `mouse_button_state(.LEFT)` | The `Button_State` for a mouse button. |
| `pointer_position()` | Two `float32` coordinates in logical window units. |

The [input guide](input.md) covers the other queries, typed text, the wheel,
the cursor, dropped files and the clipboard. [Gamepads](gamepads.md) and
[touch](gestures.md) have their own guides.

Letters run from `.A` through `.Z`, and number-row keys are `._1` through
`._9` and `._0`. See [Key and Mouse_Button](input.jai) for every name.
Escape alone leaves the window open. Call `set_exit_key(.ESCAPE)` once after
opening the window to close on that key.

- `pressed` is true if the key or button went down at least once during this poll.
- `press_count` is the number of transitions from up to down during this poll.
  This `u32` count resets to zero at the start of each poll.
- `held` is true if the key or button is down at the end of the poll.
- `released` records a transition from down to up during this poll.

Two taps within one poll set both `pressed` and `released` and give a
`press_count` of 2. The [pointer example](../../examples/pointer.jai)
switches colors when `mouse_button_state(.LEFT).press_count` is odd.
Key repeats and extra down events while held add no presses. Losing focus
releases every held key and button.

The last motion or mouse button event sets the pointer position. The origin
is the top left of the client area. X increases to the right and Y increases
downward. The position starts at `0, 0`. `set_pointer_transform()` adds an
offset and a scale to later results. Closing the window clears all input,
including the pointer position and the transform.

See the [input checks](../../verification/scenarios/input.md) for a complete
fixture and the [console checks](../../verification/scenarios/dummy-input.md)
for the rest of the input calls.

## Closing the window

After a close request, the window remains open. The caller uses
`close_window()` to wait for GPU work, release the renderer, destroy the
window and release SDL video. Calling it again has no effect. Other
active SDL subsystems stay initialized.

If a driver error prevents the renderer from confirming that work has
finished, `close_window()` logs a diagnostic and keeps the window alive.
The retiring renderer reports `active = false` until a later operation
creates a usable swapchain.
Call `close_window()` again to retry. Drawing a new frame also retries
cleanup before restarting the renderer.

If the driver reports device loss while drawing, `end_frame(owner)` or `present_clear()`
returns a diagnostic. If the shutdown wait reports device loss, `close_window()`
logs the error and releases the lost device and the window.

The [window checks](../../verification/scenarios/window.md) cover startup,
resize, minimize, restore, close, and reopen.

## Drawing rectangles

[Build the shaders](../../README.md#set-up-window-and-graphics-tools) beside
the executable. With a window open, call this function on the main thread
after processing events for the frame.

```jai
draw_scene :: () -> bool, string {
    owner, error := mrknlib.begin_frame(.{red = 17, green = 83, blue = 211});
    if owner.status != .READY return false, error;
    mrknlib.draw_rectangle(37, 29, 101, 53, .{red = 232, green = 64, blue = 31});
    return mrknlib.end_frame(owner);
}
```

`begin_frame(background: Color, rectangle_batch_limit: s32 = 0) -> Frame_Owner, string`
records the background and the logical window size. An owner with status
`.READY` opens a frame. Keep polling after `.SKIPPED` and report the
diagnostic on `.FAILED`. A nested begin or clear reports an error and
preserves the open frame. See [frame ownership](frames.md) for the
early-return pattern and [frame timing](timing.md) for elapsed time, FPS
and frame limits. Draw after a ready begin and follow the
[2D drawing scope rules](#2d-drawing-scopes).

With the default limit of `0`, the renderer groups consecutive rectangles,
[lines and circles](#drawing-lines-and-circles) in one draw. It also
groups consecutive [sprites](#drawing-sprites) that use the same texture.
[Text](#drawing-text) uses one sprite per visible glyph at scales 1
through 256. At larger scales, each visible bitmap cell uses one
sprite, including transparent cells. Clipping each cell before drawing
keeps enlarged pixels aligned. Consecutive sprites on the same atlas
page can share a draw, even across text calls.
Changing the texture, [render target](#render-targets), [effect](#color-effects)
or any parameter bit starts a new batch. Switching between sprites and
shapes also starts a new batch. Within a [3D view](#3d-camera),
consecutive `draw_triangle_3d()` calls share one draw. Each
[`draw_mesh()`](#indexed-meshes) uses a separate indexed draw.
[`draw_mesh_instances()` and `draw_mesh_instances_in_view()`](#draw-several-copies)
group copies of one mesh and texture within a call.
Rejected and culled 2D calls leave the batch unchanged. The renderer
preserves submission order across batches and keeps the whole frame
in memory.

A positive `rectangle_batch_limit` caps the number of 2D shapes or sprites
per draw for this frame. Use `1` for an unbatched reference. A negative
limit returns an error without starting a frame.

`draw_rectangle(x: float32, y: float32, width: float32, height: float32, color: Color) -> bool, string`
places the rectangle's top left at `(x, y)`. Use the same logical units
as `pointer_position()`. The window's top left is `(0, 0)`. X increases
to the right and Y increases downward. The renderer maps the logical
window to the drawable pixels.
At one pixel per unit, the example covers columns 37 through 137 and rows
29 through 81.

Each accepted call copies the color and clips the rectangle to the window or
[render target](#render-targets). The renderer skips rectangles with nonfinite
inputs or nonpositive dimensions. See [2D drawing scopes](#2d-drawing-scopes)
for the result and how to recover from a misplaced call.

Pass straight RGBA bytes with no premultiplication.
Later rectangles blend over earlier ones in submission order. Alpha 255
replaces the underlying color and alpha 0 leaves it unchanged.

`end_frame(owner: Frame_Owner) -> bool, string` presents the frame and
consumes its owner even if presentation fails or the window becomes
minimized. `cancel_frame(owner: Frame_Owner) -> bool, string` discards
the frame and consumes its owner. If a shader is missing, build it and
start a new frame on the same window. Closing the window discards any
unfinished frame and releases the vertex storage.

`frame_stats() -> Frame_Stats` returns a copy of two `s64` counts for
the most recently finished frame.

| Field | What it counts |
| --- | --- |
| `rectangle_calls` | Every `draw_rectangle()` call during the frame, including wrong-scope, skipped and fully clipped rectangles. |
| `native_draws` | Draw commands for shapes, sprites, text, triangles, and meshes, including any recorded again on a retry. |

The counts include drawing to both the window and render targets.
If `end_frame(owner)` skips or fails, the counts still include the work
done up to that point. A failure before recording any draws gives zero
native draws. Cancellation reports zero native draws. A clear-only frame
gives zero for both counts.

The counts stay unchanged through the next begin and until that frame
ends or is cancelled. Rejecting an owner leaves them unchanged. Both
counts are zero before the first frame finishes and after `close_window()`.

See the [rectangle checks](../../verification/scenarios/rectangles.md)
for clipping, draw order, blending, and empty frames.

## Drawing lines and circles

Call these procedures between `begin_frame` and `end_frame(owner)`.
They take positions and distances in logical window units or
[render target](#render-targets) texels. The renderer clips at the
viewport edges, even when the center or both endpoints lie
outside. Shapes and [sprites](#drawing-sprites) blend in call order
using straight RGBA colors.

```jai
draw_line :: (start: Vec2, end: Vec2, thickness: float32, color: Color) -> bool, string
draw_circle :: (center: Vec2, radius: float32, color: Color) -> bool, string
draw_circle_outline :: (center: Vec2, radius: float32, thickness: float32, color: Color) -> bool, string
```

- A line extends half its thickness to either side of the segment.
  The ends are flat and perpendicular to the segment at `start` and
  `end`. At one pixel per unit, a line from `(20, 40)` to `(80, 40)`
  with thickness 6 covers columns 20 through 79 and rows 37 through 42.
- A filled circle covers pixel centers closer than `radius` to `center`.
  The outer boundary is excluded.
- An outline extends inward from the same outer radius. It includes
  the inner boundary at `radius - thickness`. A thickness equal to or
  greater than the radius fills the circle.

The renderer skips zero-length lines, nonpositive radii or thicknesses,
and calls with any nonfinite coordinate or distance. These draws follow the
[2D drawing scope rules](#2d-drawing-scopes).

Edges use one sample per pixel without antialiasing. A thin stroke can
miss every sample. Rounding near edges can change which pixels appear.
At large magnitudes, `float32` rounding can erase small differences.
For example, the inner and outer radii of a large circle can round to
the same value, leaving no visible outline.

For a [2D camera](#2d-camera), convert each endpoint and center with
`world_to_screen()` using the current `window_size()`. Multiply world
radii and stroke widths by `camera.zoom` to scale them with the scene.
Leave the thickness in logical units to keep it constant on screen.
See the [shapes example](../../examples/shapes.jai) and the
[shape checks](../../verification/scenarios/shapes.md).

## 2D drawing scopes

Draw rectangles, lines, circles, outlines, sprites and text within a ready
frame. Draw on the window or in a render target, with or without a color
effect. End the 3D view before drawing an overlay in that frame.

All these draws return `true, ""` when accepted, including valid draws
that are fully clipped and skipped shape geometry. A wrong-scope call returns `false` and a
diagnostic that names the draw and the next step. Before a frame or after
`cancel_frame(owner)`, start a new frame and draw after a `.READY` result.
Within a 3D view, call `end_3d()` and retry the overlay before ending the frame.
Earlier draws and the current scope remain intact. Use
[`cancel_frame(owner)`](frames.md#recover-on-an-early-return) to abandon the whole frame.

Plain call statements can ignore results. A caller that stores a shape
procedure in a typed variable, struct field or callback parameter adds
`-> bool, string` to its procedure type. For example, a typed rectangle
procedure becomes `(float32, float32, float32, float32, Color) -> bool, string`.

Draw diagnostics can use temporary storage. Read them before calling
`reset_temporary_storage()`. To retain diagnostics past a reset, call
`copy_string(error)` with a persistent allocator active. For example,
use `push_allocator(context.default_allocator)` around the copies and
free each copy with that allocator.

The [overlay example](../../examples/scope.jai) uses explicit frame
ownership and places a white rectangle after a 3D view. Follow the
[scope scenario](../../verification/scenarios/scope.md) to run it.

## Clearing and presenting a frame

Use the [frame guide](frames.md) for loops that draw a scene. The clear
call below uses explicit event polling.

`present_clear(color: Color) -> bool, string` draws one frame in an open
window. Call it on the main thread after processing events for the frame.
The first drawable frame creates the renderer. Both renderers can also start on the first
texture upload, mesh upload or render target allocation.
Programs that only use window functions can build
without a renderer import library.

| Result | Meaning |
| --- | --- |
| `true, ""` | The selected renderer accepted the frame for presentation. |
| `false, ""` | The renderer skipped presentation. Keep polling and try again on the next frame. |
| `false` with a diagnostic | The window is closed, the frame calls are out of order, or rendering failed. You can retry a rendering failure on the same window. |

A minimized window or a drawable with either dimension zero skips drawing.
On resize, the renderer waits for the previous frame and creates new
buffers at the current pixel size. Each channel is a byte. Both renderers
use an 8-bit UNORM attachment. The window is opaque, so the background
alpha does not affect the displayed RGB.

### Renderer information

Call `renderer_info() -> Renderer_Info` on the main thread. The call reads
metadata from the selected backend. It does not allocate, create a device,
submit commands or wait for the GPU.

| Field | Meaning |
| --- | --- |
| `backend` | The build's `Renderer_Backend` selection, even before startup. |
| `active` | A usable swapchain exists. |
| `format` | The swapchain's portable `Swapchain_Format`, either `.RGBA8_UNORM` or `.BGRA8_UNORM`. |
| `device_name` | The active adapter's UTF-8 name. |
| `width`, `height` | The swapchain's extent in pixels. |

Before the first swapchain, after a failed startup or shutdown, and
while a renderer is retiring, `active` is false. The format is then
`.NONE`, the device name is empty and the extent is `0x0`.

Resizing the window changes `drawable_size()` before the next swapchain
creation. Until then, the query reports the existing swapchain. A
minimized window can have a zero drawable with the previous swapchain
still active. After drawing resumes, query again to get the current
swapchain extent.

When Vulkan reports `VK_ERROR_OUT_OF_DATE_KHR`, the swapchain is inactive
until recreation succeeds. `VK_SUBOPTIMAL_KHR` keeps the swapchain active
and schedules recreation on the next draw. If an operation tears down the
renderer, the swapchain stays absent until creation succeeds on retry.

Read the fields again after operations that can create, update or destroy
the renderer. The enum and numeric fields are values. The device name
borrows renderer storage and survives temporary-storage resets. Copy the
name before retaining it across window or graphics operations.

For code that previously read the description string, use `info.active`
and `info.backend` for decisions. Use `renderer_description(info)` for
a readable label and consume it before resetting temporary storage.
Read the previous frame counters through `frame_stats()` as before.

```jai
info := mrknlib.renderer_info();
if info.active {
    print("%\n", mrknlib.renderer_description(info));
}
```

See the [overlay example](../../examples/external/overlay/main.jai)
for the same caller on both backends.

### Direct3D 12

Direct3D 12 uses the default adapter at feature level `11_0` or higher and
two `DXGI_FORMAT_R8G8B8A8_UNORM` buffers. A hidden or occluded window can
skip presentation. The renderer waits on a queue fence before it reuses
vertex storage, descriptors or the command allocator. It also waits
before resizing the buffers or closing the window.

A frame fails if Direct3D 12 cannot resize the buffers, record or present
the frame, or wait for the GPU. `end_frame(owner)` or `present_clear()`
then returns `false` with a diagnostic. The renderer shuts down without
retrying the frame, and the window stays open. If the GPU wait during
shutdown fails without device loss, the renderer
[retries the shutdown later](#closing-the-window). Either way,
`renderer_info().active` is false, and every texture, render target and mesh
handle is invalid. Target contents are lost, including writes submitted in
the failed frame. Create the resources again in the same window, then draw
a new frame.

Drawing uses Shader Model 6.0. The renderer checks each DXIL container
and manifest entry when it first needs the corresponding pipeline.

Set `$env:MRKN_D3D12_DEBUG = '1'` before launch to request the debug
layer and print fence and device lifetime diagnostics. If the debug
layer is missing, the renderer reports that and continues without it.

### Vulkan

A suboptimal swapchain can present the current frame. The renderer
replaces it before the next draw.

If the swapchain becomes out of date, the renderer retries once unless
it has already submitted a [render target](#render-targets) write.
In that case it keeps the write and skips presentation without replaying
the frame. A second invalidation also skips presentation. Both skips
return `false, ""`.

The renderer needs a graphics queue that can present to the window and
a surface that supports BGRA or RGBA UNORM in the sRGB color space.

The renderer waits for the fences of each pending image acquisition,
submission, and presentation before it reuses or releases frame resources.
Presentation fences require Vulkan 1.1 or later,
`VK_KHR_swapchain`, `VK_KHR_get_surface_capabilities2`, and the
`swapchainMaintenance1` feature. The driver must provide either
`VK_KHR_surface_maintenance1` with `VK_KHR_swapchain_maintenance1` or
`VK_EXT_surface_maintenance1` with `VK_EXT_swapchain_maintenance1`.

The renderer keeps its image records in the default allocator for the
lifetime of each swapchain.

See the [Vulkan clear checks](../../verification/scenarios/clear.md) for
setup, pixel checks and surface failure recovery.

## Textures

With a window open, call `create_texture` or `load_texture` on the main
thread. You can upload before the first frame. Both calls return a
`Texture` and an empty string on success. On failure they return a
zeroed `Texture` and a diagnostic valid until you reset temporary storage.
You can change or free the input as soon as the call returns.

A failed upload can also shut down the renderer and invalidate every
texture, render target and mesh. This happens if the device is lost or the
wait for earlier GPU work fails. On Direct3D 12 it also happens if the copy
commands cannot be recorded, submitted or signaled. If a draw call then
reports that an older texture or mesh is not live, create all of them again.

The texture origin is the top left. X increases to the right and Y
increases downward. Storage is linear RGBA8 UNORM. Uploads preserve
the channel bytes without gamma conversion or alpha premultiplication.
[Sprites](#drawing-sprites) use nearest-neighbor sampling.

### Upload RGBA pixels

`create_texture(width: s32, height: s32, pixels: [] u8, stride: s64 = 0) -> Texture, string`
takes positive dimensions in pixels. Supply four bytes per pixel in red,
green, blue, alpha order, starting with the top row.

The stride counts bytes between row starts. Zero selects tightly packed
rows. A nonzero stride must be at least `4 * width`. The last row needs
only its pixel bytes. For example, a 3 by 2 image with a stride of 15
needs 27 bytes. The renderer skips the three padding bytes after row one.

### Load a texture from a file

Use the [image loading guide](images.md) for BMP, PNG and JPEG
support, normalized RGBA output, file limits and packaged paths.
The [external image example](../../examples/external/images/main.jai)
uses both PNG and JPEG.

### Generate mipmaps

Use `create_texture_with_mipmaps(width: s32, height: s32, pixels: [] u8, stride: s64 = 0) -> Texture, string`
for a static RGBA8 texture on either renderer. The call takes the same base
rows as `create_texture()` and rejects a missing pixel even with padded
rows. It generates and uploads a complete mip chain in one call. The
returned texture uses the same release procedure as any other texture.

Each next level halves each dimension, rounding down to a minimum of one.
For an odd dimension the last box includes the extra texel. For example,
five columns become two boxes of two and three columns. Each level
averages each box from the preceding level and rounds each channel to
the nearest byte, with halves rounded up. The operation averages the
stored RGBA8 values directly, without gamma conversion or association
with alpha. The 1 by 1 case consists of the level you supplied.

The image uses four bytes per texel across all levels, plus device
padding. A 64 by 64 texture grows from 16,384 to 21,844 bytes before
padding. Vulkan stages the upload without padding. Direct3D 12 pads each
staged row to 256 bytes and starts each level at a multiple of 512 bytes.
The same chain takes 32,260 staging bytes there. Ordinary creation and file
loading allocate one level. Callers with file-based images can pass decoded
RGBA bytes to the mipmapped constructor.

### Load a BMP file

`load_texture(path: string) -> Texture, string` takes a nonempty UTF-8
path without null bytes. Relative paths start at the working directory.
The loader accepts uncompressed Windows BMP files with a 40-byte
`BITMAPINFOHEADER`, one plane, and `BI_RGB` compression.

| File pixels | Alpha in the texture |
| --- | --- |
| 24-bit BGR | Always 255. |
| 32-bit BGRA | The fourth byte of each pixel, even if every alpha byte is zero. |

Rows include padding to a multiple of four bytes. Positive heights store
the bottom row first. Negative heights store the top row first. Both
produce the same texture orientation. The declared file size must match
the file length. The image size field can be zero or the exact length
of the padded rows. The loader rejects incomplete headers and pixel data.

### Release a texture

`Texture` holds an opaque `id: u64` and the pixel dimensions `width` and
`height` as `s32` values. Zero is an invalid ID. Copies refer to the
same resource. Changing the dimensions in a copy has no effect on it.

Call `release_texture(texture: Texture) -> bool` once per texture. It
returns `true` and invalidates every copy immediately. Queued sprites
and [meshes](#indexed-meshes) keep their image even if you release the
texture and upload another before `end_frame(owner)`. The renderer frees the
native memory after queued draws and pending GPU work finish. Invalid
or previously released IDs return `false`. Trying to release an active
[render target](#render-targets) returns `false` and leaves it intact.

Textures survive a window resize, a rejected pixel layout, or a file error.
Closing the window or shutting down the renderer invalidates every
texture. A rendering failure such as a missing default shader, a failed fence
wait, or device loss can shut down the renderer while the window remains
open. Recreate textures after a renderer restart. If the restart invalidates
a queued draw, attempting to present that frame returns an error.
Textures created after the restart remain valid.

See the [upload example](../../examples/texture.jai) and the
[texture checks](../../verification/scenarios/textures.md).

## Render targets

A render target is a [texture](#textures) you can draw into. The
[example](../../examples/targets.jai) draws a sunset between `begin_target`
and `end_target`. It then calls [`draw_sprite`](#drawing-sprites) twice
with the same texture before `end_frame(owner)`.

```jai
create_render_target :: (width: s32, height: s32) -> Texture, string
begin_target :: (target: Texture, background: Color) -> bool, string
end_target :: () -> bool, string
resize_render_target :: (target: Texture, width: s32, height: s32) -> Texture, string
```

### Draw and sample

With a window open, call `create_render_target` on the main thread.
Use positive dimensions in texels. The target keeps its size when the
window changes. A new target has no readable image yet. When upgrading,
[rebuild the shaders](../../README.md#draw-into-a-texture) before drawing.

During a drawable frame, `begin_target` saves the window viewport and
any active [effect](#color-effects). It clears the entire target to
`background` and starts ordinary drawing. Each call clears the previous
image, even if you draw nothing else.

Draw in texels with the origin at the top left, X right and Y down.
The renderer clips to the target's actual dimensions. For a [2D camera](#2d-camera),
pass those dimensions as the viewport size and use texels per world unit
for the zoom. Window size and pointer queries keep their usual units.

`end_target()` restores the window viewport and the saved effect.
Earlier window pixels stay intact. You can sample the target immediately
in the window or another target. Multiple scopes are allowed in one
frame. A sprite or mesh uses the image as it stood at that draw, even if a
later scope clears the same target.

Pass straight RGBA for the clear and all draws. To leave the background
transparent, use `.{0, 0, 0, 0}`. Targets store RGBA8 with RGB multiplied
by alpha. Sampling converts back to straight color before tint and effects,
so translucent pixels blend once over the destination. RGB at zero alpha
is black. Rounding can change the recovered RGB, especially at low alpha.

### Scope errors and lifetime

Both scope calls return `true, ""` on success. An unmatched end, a nested
target, an invalid target or a call outside a frame returns `false` with
a diagnostic and leaves drawing state intact. Uploaded textures cannot
serve as render targets. Close an effect started inside the target
before `end_target()`. If the effect is still active, `end_target()`
fails and you can close the effect and try again.

`draw_sprite()` rejects a target that has never been drawn or cleared.
It also rejects the active target, including copies with changed dimensions.
Read the diagnostic returned by `draw_sprite()`. Finish the scope before sampling.

If a target is still open, `end_frame(owner)` discards the frame with a
diagnostic. When a frame is discarded or skipped before submission, live
targets keep their previous contents and new targets stay unreadable.
Submitted writes persist across frames even if the renderer
[skips presentation](#clearing-and-presenting-a-frame).

Creation and resize return a `Texture` and an empty string on success,
or a zeroed texture and a diagnostic on failure. A successful resize
invalidates every copy of the old ID and returns a fresh, unreadable
target, even at the same size. Keep the old handle until resize succeeds.
Invalid dimensions or an allocation limit leave it usable.
Copy any diagnostic you need before resetting temporary storage.

Call [`release_texture`](#release-a-texture) when finished. Resize and
release reject the active target. Both work after `end_target()`, even
before submission. Queued draws keep their original storage until the
GPU finishes. A renderer restart invalidates all targets just like other
textures.

## Drawing sprites

Between `begin_frame` and `end_frame(owner)`, call
`mrknlib.draw_sprite(texture, .{80, 116})` to draw the whole image with
its top left at (80, 116). At the default scale, one texel covers one
logical window unit or one [render target](#render-targets) texel.

```jai
draw_sprite :: (texture: Texture, position: Vec2, source: Sprite_Source = .{}, origin: Vec2 = .{},
                scale: Vec2 = .{1, 1}, rotation: float32 = 0, tint: Color = .{255, 255, 255, 255}) -> bool, string
```

`Sprite_Source` holds `x`, `y`, `width`, and `height` as `s32` texel counts.
Four zeros select the whole texture. Otherwise, the region starts at
the top left of texel `(x, y)` and extends right and down. Both dimensions
must be positive and the entire region must fit inside the texture.
Nearest-neighbor sampling stays within that region, even at rotated edges.

The `origin` is a pivot in unscaled texels relative to the region's top
left. It can lie outside the region. The renderer scales each axis,
rotates clockwise by `rotation` radians, and places the pivot at
`position` in the current viewport. For a 2 by 2 region, `origin = .{1, 1}`
rotates the image around its center.

The renderer multiplies each straight RGBA channel by the matching
`tint` byte divided by 255. White with alpha 255 keeps the original
colors and opacity. Sprites and shapes blend over earlier draws
in call order.

`true, ""` means the call was valid, even if the sprite falls outside the
viewport. If all four corners lie beyond the same edge, the renderer
skips the draw. It clips partially visible sprites at the viewport edges.
Check `end_frame(owner)` for the presentation result.

`false` with a diagnostic leaves the drawing unchanged. The call needs
an active frame, a live texture, a valid region, and positive scale on
both axes. All
coordinates, scale factors, and angles must be finite. Transformed
coordinates must fit in a finite `float32`. You can correct an invalid
call and draw again in the same frame.

Capture both results to propagate a failed draw, as with
[`draw_text()`](#drawing-text) and [`draw_mesh()`](#indexed-meshes).

```jai
ok, error := mrknlib.draw_sprite(texture, .{80, 116});
if !ok return error;
```

Other draws leave the returned diagnostic intact. Follow the
[diagnostic lifetime rules](#2d-drawing-scopes) to retain it past a
temporary storage reset.

See the [sprite example](../../examples/sprites.jai) and the
[sprite checks](../../verification/scenarios/sprites.md).

## Color effects

Between `begin_frame` and `end_frame(owner)`, wrap shapes, sprites or
text in `begin_effect` and `end_effect`. The [effects example](../../examples/effects.jai)
applies the [built-in tint](../../shaders/tint.hlsl) to one disk.

```jai
draw_orange_disk :: () -> bool, string {
    ok, error := mrknlib.begin_effect(.[1, 0.5, 0.25, 1]);
    if !ok return false, error;
    mrknlib.draw_circle(.{240, 100}, 60, .{240, 168, 96, 255});
    return mrknlib.end_effect();
}
```

`begin_effect(parameters: [4] float32) -> bool, string` copies the four
values. Each value must be finite. The built-in tint multiplies straight
red, green, blue and alpha by the corresponding values. In the example,
the disk becomes RGB (240, 84, 24). The background clear stays unchanged.

`end_effect() -> bool, string` restores ordinary drawing. To change
parameters, end the effect and start another group. Adjacent compatible
draws can share a batch across groups with identical parameter bytes.
Changing the array you passed to `begin_effect` leaves earlier draws intact.

Both calls return `true, ""` on success. Starting a second effect on the
same output, passing invalid parameters, ending an unmatched effect or
calling outside a frame returns `false` with a diagnostic and leaves the
current state intact. If you leave an effect open, `end_frame(owner)`
discards the entire frame and reports the missing `end_effect()`. Every
new frame starts with ordinary drawing, even after a failure or a window
restart.

### Build a custom effect

Each shader build selects one HLSL function shared by shapes and sprites.
For example, save this function as `swap.hlsl` in the project root.

```hlsl
float4 effect(float4 color, float4 parameters) {
    return color.bgra * parameters;
}
```

`color` holds normalized straight RGBA. For a sprite, the renderer samples
the selected texture region and multiplies by the sprite's tint first.
For a shape, the renderer checks coverage before calling `effect`.
The function receives the four parameters in order as 16 bytes of
fragment constants. Return straight RGBA for source-over blending. Keep
the function in one standalone file without preprocessor directives,
extra bindings or global variables. The [shader guide](../../shaders/README.md)
describes the input and texture bindings.

Close the example before rebuilding. Run these commands after the
[example setup](../../README.md#apply-a-color-effect).

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Effect .\swap.hlsl
if ($LASTEXITCODE) { throw 'Custom effect build failed' }
.\build\effects.exe
```

The middle disk now switches between brown and blue. Rebuild without
`-Effect` to restore the tint. Use a trusted local build and keep its files
together and unchanged while the renderer is open. Pipelines can stay
cached until a resize or restart. Reopen the window after a rebuild.

For Direct3D 12, add `-Backend d3d12` to the shader build command.
Both renderers load `rectangle.effect.frag` for shapes and
`sprite.effect.frag` for sprites on demand. Vulkan reads `.spv`
files in `shaders` beside the executable. Direct3D 12 reads `.dxil` files
in `dxil` beside the executable.
Each renderer checks the effect against `effects.sha256` in that folder.
A missing effect or digest mismatch makes `end_frame(owner)` fail with a
diagnostic. You can draw the next frame without an effect and keep
using your textures. Ordinary drawing needs none of the three effect files.

## Measuring text

The [measurement example](../../README.md#measure-text) loads a font once
and measures text at two sizes. Call the font procedures on the main
thread. Loading, measuring and releasing a font work without a window.

### Font lifetime

`load_font(path: string) -> Font, string` reads a trusted local file in
the [supported BDF 2.1 subset](../../assets/fonts/README.md). Use a
nonempty UTF-8 path without null bytes. Relative paths resolve from the
working directory. Once the call returns, the library no longer needs
the file or the path string.

Success returns a live `Font` and an empty string. Treat its `id` as
opaque. A failed load returns a zero handle and a diagnostic. Read the
diagnostic before resetting temporary storage.

`release_font(font: Font) -> bool` frees the font and invalidates every
copy of the handle. It returns `true` once and `false` for a zero or
released handle. Release each successful load, even if you close the
window or reset temporary storage.

For a label without a font file, use
[`measure_default_text` and `draw_default_text`](fonts.md). The
[external label example](../../examples/external/label/main.jai)
uses the built-in font on both renderers.
For a TrueType file, use [`load_truetype_font`](fonts.md#truetype-text) at the desired
pixel size, then measure, draw and release the returned font.

### Text metrics

`measure_text(font: Font, text: string, scale: s32 = 1) -> Text_Metrics, string`
takes a positive integer scale for the rasterized font. The text only
needs to remain valid during the call. Success returns the metrics and
an empty string. An invalid handle, a nonpositive scale, or a result
outside the `s64` range returns zeroed metrics and a diagnostic.

The fields of `Text_Metrics` are `s64` values. Distances are measured
in scaled raster pixels from the top left with Y increasing downward.

| Field | Meaning |
| --- | --- |
| `width` | Largest line advance. Each line sums the scaled horizontal glyph advances, including leading and trailing spaces. BDF fonts use `DWIDTH` for this advance. |
| `first_baseline` | Distance from the top of the first line to its baseline, equal to the scaled font ascent. |
| `line_height` | Scaled sum of ascent, descent and the nonnegative line gap. BDF fonts have a zero line gap. The baseline of zero-based line `i` is `first_baseline + i * line_height`. |
| `line_count` | Number of lines, including blank lines. |
| `height` | `line_count * line_height`. |
| `fallback_count` | Number of glyph substitutions. A literal `?` adds zero. |

Width and height describe the layout box. Glyphs may leave blank
space or extend horizontally beyond their advance. An empty string
reserves one line with zero width. LF, CR, and CRLF each start one new
line. A final break adds an empty line.

The library reads the full UTF-8 byte count, including embedded nulls.
Apart from line breaks, each Unicode scalar selects one glyph. A missing
glyph uses `?` once. A malformed sequence consumes one invalid byte at a
time, using `?` for each. For example, the truncated pair of bytes
`E2 82` yields two substitutions. The next valid character keeps its
own advance.

Text runs left to right in input order. There is no kerning, shaping,
normalization, bidirectional layout, tab expansion, or wrapping. See
the [measurement checks](../../verification/scenarios/measure.md) for
exact metrics and fallback examples.

## Drawing text

After a successful `begin_frame`, use the same font, UTF-8 text and
integer scale as [`measure_text()`](#measuring-text).

```jai
draw_text :: (font: Font, text: string, position: Vec2, scale: s32 = 1,
              tint: Color = .{255, 255, 255, 255}) -> bool, string
```

`position` is the top left of the layout box. Each line starts at
`position.x`. The first baseline is at `position.y + first_baseline`.
Each additional line moves down by `line_height`. At scale 1, each
raster pixel covers one logical window unit or one [render target](#render-targets)
texel on each axis. In a high-DPI window, a logical unit can span
multiple drawable pixels. Use whole coordinates to align text to the
logical window or render target grid.
With the bundled font, drawing `"Café ?\nA B"` at (116, 40) and scale 2
gives a 72 by 52 box with baselines at 62 and 88.

Glyph bearings place each rasterized glyph relative to the current
pen on the baseline. In BDF, the `BBX` offsets place the lower left
corner, with positive offsets moving right and up. The pen moves by
the scaled horizontal advance. The viewport clips glyphs that cross
its edges. Ink can extend beyond the measured width or line box.
Space advances without drawing. Supply blank rows for space in the BDF.

Set `tint` to straight RGBA bytes. The default ink is opaque white.
BDF masks have transparent unset bits. TrueType masks use antialiased
coverage. Glyphs use [sprite](#drawing-sprites) sampling and blend in
call order with shapes, sprites and other text.
A [custom effect](#color-effects) that replaces zero alpha can also
color the transparent pixels inside a glyph's bitmap.

Success returns `true, ""`, including for empty or fully clipped text.
The text bytes only need to last through the call. An inactive frame,
invalid font, nonfinite position, invalid scale, layout overflow or
failed atlas upload returns `false` and a diagnostic. The call queues
no partial text. Read the diagnostic before resetting temporary storage.
Check `end_frame(owner)` for shader and presentation errors.

The first visible glyph on a page uploads up to 128 consecutive glyphs
from the font. Later draws reuse that page at any scale and tint.
`release_font()` invalidates the handle immediately. Queued glyphs keep
their images until the GPU finishes. Closing the window or resetting
the renderer drops GPU images. A live font still measures text and
uploads fresh pages on its next draw.

See the [text example](../../README.md#draw-text) and the
[drawing checks](../../verification/scenarios/text.md).

## 2D transforms

`Vec2` holds `float32` coordinates `x` and `y`. For screen positions, use
logical window units with the origin at the top left, X right and Y down.
In this left-handed 2D system, positive angles turn clockwise from +X
toward +Y.

`Transform2` defaults to the identity. Its three `Vec2` columns are
`x_axis`, `y_axis` and `offset`. Points are column vectors. The image of
`(x, y)` is `x * x_axis + y * y_axis + offset`.

| Call | Result |
| --- | --- |
| `translation(offset: Vec2) -> Transform2` | Adds the offset in the same units as the point. |
| `rotation(radians: float32) -> Transform2` | Rotates about the origin. A positive quarter turn maps `(1, 0)` to `(0, 1)`. |
| `scaling(factors: Vec2) -> Transform2` | Multiplies each coordinate by its unitless factor. Negative factors reverse direction. A zero factor collapses an axis. |
| `compose(outer: Transform2, inner: Transform2) -> Transform2` | Applies `inner` first, then `outer`. |
| `transform_point(transform: Transform2, point: Vec2) -> Vec2` | Maps the point, including translation. |
| `inverse(transform: Transform2) -> Transform2, bool` | Returns the reverse mapping and `true` on success. Check the flag before using the result. |

This program scales `(3, 4)` to `(6, 12)`, rotates it to `(-12, 6)`, then
moves it to `(8, 11)`. The inverse maps it back to `(3, 4)`. The printed
coordinates can differ slightly due to rounding.

```jai
#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    stretch := mrknlib.scaling(.{2, 3});
    turn := mrknlib.rotation(1.5707964);
    move := mrknlib.translation(.{20, 5});
    forward := mrknlib.compose(move, mrknlib.compose(turn, stretch));
    point := mrknlib.transform_point(forward, .{3, 4});
    back, ok := mrknlib.inverse(forward);
    assert(ok);
    original := mrknlib.transform_point(back, point);
    print("% % -> % %\n", point.x, point.y, original.x, original.y);
}
```

### Precision and failure

Use finite inputs and keep results within the finite `float32` range.
Only `inverse` checks for invalid values. In the other calls, nonfinite
inputs and overflow can produce NaN or infinity. Very small components
can round to zero.

`inverse` returns the identity and `false` for nonfinite inputs, a zero
determinant, or an inverse that becomes nonfinite or singular after
rounding to `float32`. It computes the determinant in `float64` and
uses no minimum scale cutoff.

For the points in this example, allow an absolute error of `0.0001`
logical unit per coordinate. A successful inverse cannot recover
information lost to rounding. Large offsets, nearly parallel axes
and repeated composition can increase the error.

## 2D camera

`Camera2` holds a world-space `center: Vec2` and a `zoom: float32` in
logical units per world unit. The defaults are `(0, 0)` and `1`. The
camera center maps to the middle of the viewport. In both coordinate
systems, X increases to the right and Y increases down. `rotation` turns
the view and `offset` moves the center away from the middle. Both default
to zero, as in this section. The [camera guide](cameras.md#2d-camera)
covers them, camera matrices and the change from raylib's top-left offset.

| Call | Result |
| --- | --- |
| `world_to_screen(camera: Camera2, world: Vec2, size: Vec2) -> Vec2, bool` | Maps a world point to a drawing position in logical units. |
| `screen_to_world(camera: Camera2, screen: Vec2, size: Vec2) -> Vec2, bool` | Maps a logical position such as the pointer to a world point. |

Both calls work without a window. The viewport starts at `(0, 0)` in
the top left. For a window, pass the width and height from `window_size()`
as `size`. Read them again after polling events so the drawing and pointer
use the same viewport after a resize. The renderer converts logical units
to drawable pixels. Neither camera call clips points outside the viewport.

For each axis, the screen coordinate is
`size / 2 + (world - center) * zoom`. The inverse gives
`center + (screen - size / 2) / zoom`. The
[camera example](../../examples/camera.jai) also multiplies the marker
width and height by `zoom` when drawing.

With `center = (20, 20)` and `zoom = 2`, the marker at `(100, 60)` lies
160 logical units right and 80 down from the viewport center. Its screen
position is `(480, 260)` at 640 by 360 and `(560, 320)` at 800 by 480.
Each position maps back to `(100, 60)` with its corresponding size.

### Camera errors and precision

Check the returned flag before using the point. A valid conversion
returns `true`. Both calls return `(0, 0)` and `false` for any nonfinite
input, a zoom or viewport dimension at or below zero, or a nonfinite
result after rounding to `float32`.

For the example above, allow an absolute error of `0.0001` per coordinate
in the output units. The calculations use `float64` intermediates and
combine the two largest terms by magnitude first to preserve small offsets
when large terms cancel. Very large positions or small zooms can still
map distinct world points to the same `float32` screen position. A
successful round trip cannot recover that lost precision.

## 3D camera

The [3D example](../../examples/camera3.jai) uses a perspective camera
to draw opaque triangles in the window. It draws a 2D cross over the
finished view. To pick objects under the pointer or move the camera from
input, see the [camera guide](cameras.md#3d-camera).

| Call | Result |
| --- | --- |
| `begin_3d(camera: Camera3) -> bool, string` | Starts a view in the current frame. Captures the camera and the drawable aspect ratio. |
| `draw_triangle_3d(a: Vec3, b: Vec3, c: Vec3, color: Color) -> bool, string` | Copies one triangle in world coordinates. The color must have alpha 255. |
| `end_3d() -> bool, string` | Ends the view and restores 2D drawing in logical window units. |

Each view starts with depth 1 and retains the existing window colors.
Triangles and [indexed meshes](#indexed-meshes) share depth within the view.
At each pixel, a smaller depth replaces both color and depth. Equal
depth keeps the first color. A second view in the same frame starts
with fresh depth, even if it uses the same camera. Empty views draw
nothing. The 2D overlay ignores depth.

### Axes and projection

`Vec3` holds `x`, `y`, and `z` as `float32`. The world is right-handed.
The default camera looks along negative Z, with positive X to the right
and positive Y up. Front faces wind counterclockwise as seen by the
camera. The renderer culls back faces.

| `Camera3` field | Type | Default | Meaning |
| --- | --- | --- | --- |
| `position` | `Vec3` | `(0, 0, 0)` | Eye position |
| `target` | `Vec3` | `(0, 0, -1)` | World point on the center line |
| `up` | `Vec3` | `(0, 1, 0)` | Reference direction for the top of the view |
| `fov_y` | `float32` | π/3 | Vertical field of view in radians |
| `near` | `float32` | 0.1 | Distance to the near plane |
| `far` | `float32` | 1000 | Distance to the far plane |

The forward axis points from `position` to `target`. The right axis is
the normalized cross product of forward and `up`. The view's up axis is
right crossed with forward. All three axes have unit length.

For a world point, subtract `position` and take dot products with right,
view up, and forward to get `x`, `y`, and forward distance `d`.
With column vectors, the view coordinates are `(x, y, -d, 1)`.
For drawable dimensions `W` and `H` in pixels, let `a = W / H` and
`s = 1 / tan(fov_y / 2)`. Projection gives these clip coordinates.

```text
(s*x/a, -s*y, (d - near)*far/(far - near), d)
```

The renderer clips triangles before dividing by `d`. The near plane
maps to depth 0 and the far plane to 1. A fragment at depth 1 fails
the strict depth test. After division, normalized coordinates `(u, v)`
map to `((1 + u)*W/2, (1 + v)*H/2)` from the top left. For example,
at a vertical field of view of π/2, a point one unit right of center
at distance two projects to `(500, 200)` in an 800 by 400 viewport.

### Limits and recovery

All three calls return `true, ""` on success. A rejected call returns
`false` and a diagnostic. Earlier draws and the current view stay intact.
A valid triangle can still be clipped, culled, or hidden by depth.

- Start a view after `begin_frame` succeeds. Finish any other view,
  render target, or effect first. The window must have a positive drawable size.
- All camera fields and triangle coordinates must be finite. The eye and
  target must differ. The up direction must be nonzero and cannot point
  along the forward axis in either direction. Use `0 < fov_y < π` and
  `0 < near < far`.
- Three collinear points or repeated vertices give an error. Projection
  uses `float64` intermediates and rejects nonfinite `float32` clip
  coordinates. Rounding can leave closely spaced surfaces at equal depth.
- Calls to draw 2D shapes, sprites and text or to start a render target
  or effect return `false` and direct the caller to `end_3d()`. Follow the
  [scope rules](#2d-drawing-scopes) to draw an overlay.
- If the view is still open, `end_frame(owner)` discards the frame and reports
  the missing `end_3d()`. The next frame starts in 2D.

## Indexed meshes

The [mesh example](../../examples/mesh.jai) draws one textured cube
twice. The [cube data](../../examples/shared/cube.jai) uses four vertices
per face so each face has its own texture coordinates. Two triangles
on the same face share the vertices along their diagonal.

```jai
create_mesh :: (vertices: [] Mesh_Vertex, indices: [] u32) -> Mesh, string
draw_mesh :: (mesh: $Mesh_Type/Mesh, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string
draw_mesh :: (mesh: Mesh, texture: Texture, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string
draw_mesh_instances :: (mesh: Mesh, instances: [] Mesh_Instance) -> bool, string
draw_mesh_instances :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance) -> bool, string
draw_mesh_instances_in_view :: (mesh: Mesh, instances: [] Mesh_Instance) -> bool, string
draw_mesh_instances_in_view :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance) -> bool, string
release_mesh :: (mesh: Mesh) -> bool
```

### Create the mesh

Call `create_mesh()` with an open window. Each `Mesh_Vertex` holds
`position: Vec3` in local coordinates and `uv: Vec2` in normalized
texture coordinates. All components must be finite. Supply one or
more triples of zero-based indices into the vertex array. Each triple
defines one triangle. Degenerate triangles cover no pixels.

The library accepts up to 16,777,216 vertices so every index fits in
24 bits. The two arrays together can occupy up to 1 GiB at 20 bytes
per vertex and 4 bytes per index. Textures and meshes share the device's
memory and allocation limits, so smaller uploads can still fail.

Success returns a `Mesh` and an empty string. Failure returns a zero
handle and a diagnostic. The renderer copies the arrays into one
immutable buffer. You can change or free both arrays as soon as
`create_mesh()` returns.

### Draw in a 3D view

Call `draw_mesh(mesh)` with a live mesh between
[`begin_3d()` and `end_3d()`](#3d-camera) to draw in opaque white.
Add `transform` and `tint` as named arguments to position and color the mesh.

```jai
ok, error := mrknlib.draw_mesh(mesh, transform = pose, tint = color);
```

Add `texture = image` to use a caller-owned texture. An explicit texture
must be live. Passing `Texture.{}` or a released handle returns an error.
A [render target](#render-targets) must have contents from a completed
target scope. Each call captures the transform and tint and reuses the
uploaded geometry.

`Transform3` holds four `Vec3` values. The first three are the columns
of the linear transform. By default they are the unit X, Y, and Z axes
and the offset is zero. A local position `(x, y, z)` maps to this world point.

```text
x * x_axis + y * y_axis + z * z_axis + offset
```

The camera projects and clips the transformed triangles. Counterclockwise
faces point toward the viewer. A reflection reverses winding and swaps
which faces survive back-face culling. To keep the same sides visible,
swap two indices in every triangle before upload.

The renderer interpolates UVs with perspective correction. The top left
is `(0, 0)` and the bottom right is `(1, 1)`. Nearest sampling selects
`floor(u * width)` and `floor(v * height)`, clamped to the outer texels.
The shader multiplies each straight RGB channel by the corresponding
tint byte divided by 255, without gamma conversion. Values close to
halfway between two byte values can round to either one. Sampling a
target first converts back to straight RGB. Uploaded texture alpha
has no effect. Meshes write opaque color and depth. Tint alpha must be 255.

Success returns `true, ""`, even for a fully clipped or hidden mesh.
Failure returns `false` and a diagnostic without changing earlier draws.
All transform components must be finite. The renderer stores the
combined transform and projection as `float32`. It rejects a draw if
any absolute clip coordinate could exceed `3.4e38` based on the largest
absolute vertex coordinate along each axis. This conservative check can
reject extreme transforms even when the actual vertices would fit.

### Choose a texture filter

Select a `Texture_Filter` per textured mesh draw. Omitted filtering uses
`.NEAREST`. Choose it for sharp texel edges and existing images.

| Filter | Sampling | Textures |
| --- | --- | --- |
| `.NEAREST` | One texel from level zero, using the UV rule above. | Static textures and initialized render targets on either renderer. |
| `.LINEAR` | Bilinear interpolation between the four neighboring level-zero texels. | Static textures and initialized render targets on either renderer. |
| `.TRILINEAR` | Bilinear sampling in the two neighboring mip levels, blended by the fractional level selected from the screen-space UV footprint. Magnification uses level zero. | Static textures from [`create_texture_with_mipmaps()`](#generate-mipmaps), including 1 by 1. |

All modes clamp to the whole texture's outer texels. For a target,
`.LINEAR` interpolates the stored premultiplied RGBA and then converts
the result back to straight RGB. Sprites and text keep their existing
nearest sampling and sprite rectangle bounds.

Inside a 3D view, use the required `filter` argument on a textured
overload. These excerpts assume `mesh`, `image`, `pose`, and `copies`
are available in a function that returns a diagnostic string.

```jai
drawn, draw_error := mrknlib.draw_mesh(mesh, image, filter = .LINEAR, transform = pose);
if !drawn return draw_error;
visible, group_error := mrknlib.draw_mesh_instances_in_view(mesh, image, copies, filter = .TRILINEAR);
if !visible return group_error;
```

`draw_mesh_instances()` accepts the same arguments as the culled form.
Each group shares a texture and filter. Choose a separate draw for a
different filter. This leaves the usual draw order and 1,024-copy
split in effect. Filtering belongs to the queued draw and the same
texture can appear with several filters in one frame.

When using positional arguments, pass the filter immediately after
the texture for a scalar draw, or after `instances` for a group.
Existing procedure types still select the original overloads.
A stored filtered procedure includes `Texture_Filter` at that position.

Both renderers reject `.TRILINEAR` with an ordinary texture or a render
target, even for an empty or fully culled group. Vulkan also rejects
smooth filtering if the device cannot sample RGBA8 linearly. Rejected
draws enqueue no copies. A missing or invalid smooth shader package
reports a file diagnostic at presentation and draws nothing. Nearest
draws still work, and textures and meshes stay valid. Rebuild the shaders
for the selected backend in the executable directory, then retry the frame.

### Draw several copies

When several objects share a mesh, pass their transforms and colors in
one call inside the 3D view. Each `Mesh_Instance` has
`transform: Transform3` and `tint: Color`. The defaults are the identity
transform and opaque white.

```jai
copies := mrknlib.Mesh_Instance.[
    .{transform = .{offset = .{-2, 0, -6}}},
    .{transform = .{offset = .{2, 0, -6}}, tint = .{255, 151, 101, 255}}
];
ok, error := mrknlib.draw_mesh_instances(mesh, instances = copies);
```

Add `texture = image` to texture every copy with the same image.

```jai
ok, error := mrknlib.draw_mesh_instances(mesh, instances = copies, texture = image);
```

`draw_mesh_instances()` submits every copy, even outside the view.
For scenes with many offscreen objects, use `draw_mesh_instances_in_view()`
to skip copies the renderer can prove are outside the current view.

```jai
ok, error := mrknlib.draw_mesh_instances_in_view(mesh, instances = copies, texture = image);
```

The renderer tests a box centered at the mesh origin. Each half-size
is the largest absolute vertex coordinate on that axis. The renderer
projects the box with the same transform as the vertices and allows
for rounding. It keeps any box that might touch or intersect the view.
The box and the separate ranges for clip coordinates can keep some
invisible copies.

When storing an overloaded mesh draw procedure, declare the variable's
type explicitly. To select between textured draws with and without
culling, use the existing textured signature.

```jai
draw: (mrknlib.Mesh, mrknlib.Texture, [] mrknlib.Mesh_Instance) -> bool, string =
    mrknlib.draw_mesh_instances;
if cull draw = mrknlib.draw_mesh_instances_in_view;
ok, error := draw(mesh, image, copies);
```

Use `(mrknlib.Mesh, [] mrknlib.Mesh_Instance) -> bool, string` to select
the solid overload. For scalar draws, use
`(mrknlib.Mesh, mrknlib.Transform3, mrknlib.Color) -> bool, string` for solid
or insert `mrknlib.Texture` as the second parameter for textured.
Pass every argument when calling through a stored procedure.

Both forms preserve the pixels and order of individual `draw_mesh()`
calls. Equal depth keeps the earlier color, including across calls.
Both renderers split the remaining copies into groups of up to 1,024.
For example, 1,025 submitted copies add two native draws to
`frame_stats()` on a single recording.

The call captures the copies it needs before returning. You can change or
free the array immediately. As with `draw_mesh()`, the mesh and any
explicit texture must be live, and any render target must have contents.
With these conditions met,
an empty array or a fully culled call succeeds without queuing a draw
or clearing depth.

Success returns `true, ""`. A bad array, invalid transform or translucent
tint rejects the whole call with `false` and a diagnostic, even for a
copy outside the view. Earlier draws and the active view stay intact.
The frame can hold up to 1 GiB of instance data across all calls,
currently 80 bytes per copy. The input array must fit the remaining
capacity before culling. Only retained copies count against later
calls. Available memory can be lower.

See the [mixed drawing checks](../../verification/scenarios/instances.md)
for overlap and ordering, the [frustum checks](../../verification/scenarios/frustum.md)
for boundary cases, and the [benchmark](../../verification/scenarios/benchmark.md)
for submission counts and timings.

### Directional lighting

Use [directional mesh lighting](lighting.md) to draw an indexed mesh with
authored normals and one world-space light. Draw one material
in a scalar call or submit copies with the same light and texture. The
[standalone example](../../examples/external/lighting/main.jai) uses the
same positions, UVs and indices in its lit and unlit modes.

### Release the mesh

`Mesh.id` is an opaque `u64`. Zero is invalid. `release_mesh()` returns
`true` once and invalidates all copies immediately. An invalid or stale
handle returns `false`. Queued draws keep the buffer until the frame is
discarded or the GPU finishes the work. Release any caller-owned texture
separately. For solid draws the renderer owns its white image and reuses
it until shutdown.

Meshes survive window resizes. Closing the window or restarting the
renderer invalidates every mesh. Recreate meshes and textures after a
restart. Copy diagnostics before resetting temporary storage.

See the [mesh checks](../../verification/scenarios/mesh.md) for UV
orientation, depth, rejected indices, and buffer reuse.

## Static OBJ models

The [model example](../../examples/model.jai) loads the
[cabin](../../assets/models/cabin.obj) into CPU memory, then uploads
the geometry with [`create_mesh()`](#indexed-meshes). Supply the texture
separately when calling `draw_mesh()`.

```jai
load_obj :: (path: string) -> Model, string
release_model :: (model: *Model)
```

### Accepted OBJ records

Use a nonempty file up to 1 MiB. Each line holds one record, with
spaces or tabs between fields. Use LF or CRLF line endings. The last
line can omit its newline. Blank lines and text after `#` are ignored.
The file can contain up to 65,536 records of each kind.

| Record | Meaning |
| --- | --- |
| `v x y z` | Position in local coordinates. |
| `vt u v` | Texture coordinates with the origin at the bottom left. The loader stores `(u, 1 - v)` for the top-left origin used by meshes. |
| `f 1/1 2/2 3/3` | One triangle. Each corner gives a position index and a texture coordinate index, separated by `/`. |

Coordinates are decimal numbers with an optional sign and optional
`e` or `E` exponent. Each number must fit in 64 bytes and round to a
finite `float32`. Each index uses only decimal digits, starts at one
and refers to an earlier record of its kind. Include at least one face.

Triangulate polygons before export. The loader rejects relative indices,
missing UVs, normals, materials, groups and all other record types.
It preserves positions, face order and winding.

### Model data and ownership

`load_obj()` works without a window. Pass a nonempty UTF-8 path without
null bytes. Success returns a `Model` and an empty string.

- `vertices: [] Mesh_Vertex` contains one vertex per distinct pair of
  indices, in order of first use. Two UVs at one position give separate
  vertices along a texture seam.
- `indices: [] u32` contains three zero-based vertex indices per triangle.
- `min: Vec3` and `max: Vec3` bound the referenced positions along each axis.
  Unused positions do not affect the bounds.

The caller owns both arrays. They use `context.default_allocator` and
survive temporary storage resets, even under `push_allocator(temp)`.
Copies of the model or its slices borrow the same arrays. Keep the
original slices intact and call `release_model(*model)` once on the owner.
This frees both arrays and clears the owner. All borrowed slices expire
at that point. Releasing the cleared owner again has no effect.

With a window open, pass both arrays to `create_mesh()`. Release the CPU
model as soon as that call returns, even if the upload failed. The mesh
has its own lifetime.

On failure, `load_obj()` frees partial data and returns a zero model and
a diagnostic. Invalid records include the line number and cause.
Copy diagnostics before resetting temporary storage. The
[model checks](../../verification/scenarios/model.md) compare loaded
and directly supplied geometry and verify recovery after bad faces.

## Optional audio

Audio starts only when you call `open_audio()`. Load a short WAV file once
and play it as often as needed. Call all audio procedures on the main thread.

```jai
open_audio       :: () -> bool, string
load_sound       :: (path: string) -> Sound, string
play_sound       :: (sound: Sound, volume: float = 1.0) -> Voice, string
is_sound_playing :: (voice: Voice) -> bool
set_sound_volume :: (voice: Voice, volume: float) -> bool
stop_sound       :: (voice: Voice) -> bool
release_sound    :: (sound: Sound) -> bool
close_audio      :: ()
```

`open_audio()` returns `true, ""` on success or `false` and a diagnostic
on failure. The session owns one
[SDL audio reference](https://wiki.libsdl.org/SDL3/SDL_Init) and one
[logical playback device](https://wiki.libsdl.org/SDL3/SDL_OpenAudioDevice).
SDL chooses the output format. A second open fails without disturbing
the session. If output is unavailable,
you can keep drawing, poll input, and retry without calling `close_audio()`.

`load_sound()` requires an open output. Pass a nonempty UTF-8 path without
null bytes. The call reads and decodes the file without playing it. On
failure it returns a zero `Sound` and a diagnostic. Copy any audio
diagnostics you need before resetting temporary storage.

### WAV files and sample format

Use a little-endian RIFF/WAVE file up to 64 MiB including headers. The
RIFF size must match the file. Supply one PCM `fmt ` chunk of 16 bytes,
or 18 bytes with a zero extension length, before one nonempty `data`
chunk. The decoder skips other chunks. Pad odd-sized chunks by one byte.

Samples must be signed 16-bit PCM at 8,000 to 192,000 Hz, in complete
mono or stereo frames. The decoder divides each sample by 32,768 and
stores it as `float32` at the original rate. Stereo samples alternate
left and right, starting with the left channel.

### Clip lifetime

A successful load returns a `Sound` and an empty string. Its nonzero
`id: u64` identifies the clip. The fields `frames: s64`, `channels: s32`,
and `sample_rate: s32` describe the source. Duration in seconds is
`(cast(float64) sound.frames) / sound.sample_rate`.

The session stores the samples with the `context.default_allocator`
captured when you opened audio. Clips survive temporary storage resets.
Copies of a `Sound` refer to the same clip. `release_sound()` frees the
clip once and returns `true`. An unknown or expired ID returns `false`.

### Playback and volume

`play_sound()` starts one playthrough and returns a `Voice` with a nonzero
`id: u64` and an empty error string. Each play has its own
[copy of the decoded samples](https://wiki.libsdl.org/SDL3/SDL_PutAudioStreamData).
Voices can overlap, even for the same clip. Releasing the clip prevents
new plays and leaves its voices running. A closed output, an invalid
clip or volume, or a playback setup failure returns a zero `Voice` and
a diagnostic.

Volume is a linear gain from `0.0` to `1.0` inclusive. Zero mutes the voice
while playback continues. The default `1.0` preserves the sample level.
Use `set_sound_volume()` to change just that voice. Nonfinite or out-of-range
values fail without changing the gain. SDL converts each voice to the
output format and [mixes the voices](https://wiki.libsdl.org/SDL3/SDL_BindAudioStreams).
Reduce the gains if overlapping sounds clip.

`is_sound_playing()` returns `true` while samples remain to be mixed.
`stop_sound()` discards the rest of that voice. The device may still play
samples it already buffered after a stop, volume change, or completion.
Both control calls return `true` on success. All three calls return
`false` for an unknown, stopped, or finished voice.

Playback finishes without polling. The session frees each finished stream
when you check or control that voice, start another play, or close audio.
`close_audio()` stops all voices, closes output, and frees the remaining
clips. Calling it again has no effect. Old clip and voice handles stay
invalid after reopening. The window and audio have independent lifetimes.
You can close either one first.
