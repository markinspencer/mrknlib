# Renderers, shaders and packaged files

## Choose a renderer

Vulkan is the default. Both Windows renderers support 2D drawing,
textures, render targets, effects, text and [3D drawing](3d.md).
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

Both renderers can clear a window without shader files. To draw geometry, [build the shaders](../../shaders/README.md)
for the same backend. The executable directory determines the shader paths.
Vulkan uses its `shaders` subdirectory. Direct3D 12 uses `dxil`. Each
subdirectory contains its own `defaults.sha256`, `effects.sha256`,
`filtering.sha256` and `vertex-colors.sha256`. The last two belong
to smooth mesh sampling and meshes with colors on the vertices.
If a file is missing, old or has the wrong format, `end_drawing()` returns the
renderer and the file. After that everything you loaded counts as unloaded. Put the file back
and start the program again.

See the [renderer checks](../../verification/scenarios/renderers.md)
to compare both builds and inspect startup errors, pixels and shutdown.

## Renderer information

Call `renderer_info() -> RendererInfo` on the main thread. The call reads
metadata from the selected backend. It does not allocate, create a device,
submit commands or wait for the GPU.

| Field | Meaning |
| --- | --- |
| `backend` | The build's `RendererBackend` selection, even before startup. |
| `active` | A usable swapchain exists. |
| `format` | The swapchain's portable `SwapchainFormat`, either `.RGBA8_UNORM` or `.BGRA8_UNORM`. |
| `device_name` | The active adapter's UTF-8 name. |
| `width`, `height` | The swapchain's extent in pixels. |

Before the first swapchain, after a failed startup or shutdown, and
while a renderer is retiring, `active` is false. The format is then
`.NONE`, the device name is empty and the extent is `0x0`.

Resizing the window changes `get_render_width()` before the next swapchain
creation. Until then, the query reports the existing swapchain. While the
window is minimized, `get_render_width()` keeps the last size and the previous
swapchain can stay active. After drawing resumes, query again to get the current
swapchain extent.

When Vulkan reports `VK_ERROR_OUT_OF_DATE_KHR`, the swapchain is inactive
until recreation succeeds. `VK_SUBOPTIMAL_KHR` keeps the swapchain active
and schedules recreation on the next draw. If an operation tears down the
renderer, the swapchain stays absent until creation succeeds on retry.

Read the fields again after operations that can create, update or destroy
the renderer. The enum and numeric fields are values. The device name
borrows renderer storage and survives temporary-storage resets. Copy the
name before retaining it across window or graphics operations.

Use `info.active` and `info.backend` for decisions and
`renderer_description(info)` for a readable label.

```jai
info := mrknlib.renderer_info();
if info.active {
    print("%\n", mrknlib.renderer_description(info));
}
```

See the [overlay example](../../examples/external/overlay/main.jai)
for the same caller on both backends.

## Direct3D 12

Direct3D 12 uses the default adapter at feature level `11_0` or higher and
two `DXGI_FORMAT_R8G8B8A8_UNORM` buffers. The renderer waits on a queue
fence before it reuses vertex storage, descriptors or the command
allocator. It also waits before resizing the buffers or closing the window.

A frame fails if Direct3D 12 cannot resize the buffers, record or present
the frame, or wait for the GPU. `end_drawing()` then returns `false` and the
reason. The renderer shuts down without
retrying the frame, and the window stays open. If the GPU wait during
shutdown fails without device loss, the renderer
[retries the shutdown later](#errors-while-closing). Either way,
`renderer_info().active` is false, and every texture, render texture and mesh
handle is invalid. Pictures in render textures are lost, including writes submitted in
the failed frame. Create the resources again in the same window, then draw
a new frame.

Without `.VSYNC_HINT` a frame may tear where Windows allows it. For a
[see-through window](windows.md#see-through-windows) DirectComposition shows the buffers
above the window.

Every call that draws works here as on Vulkan. [Own shaders](shaders.md#direct3d-12) have a few
limits of their own, and some of their pixels can differ.

Drawing uses Shader Model 6.0. The renderer checks each DXIL container
and manifest entry when it first needs the corresponding pipeline.

Set `$env:MRKN_D3D12_DEBUG = '1'` before launch to request the debug
layer and print fence and device lifetime diagnostics. The program prints
what the layer finds. If the debug layer is missing, the renderer reports
that and continues without it.

## Vulkan

A suboptimal swapchain can present the current frame. The renderer
replaces it before the next draw.

If the swapchain becomes out of date, the renderer retries once unless
it has already drawn into a [render texture](textures.md#render-textures).
In that case it keeps that picture and shows nothing for this frame. The same
happens if the swapchain is out of date a second time. `end_drawing()` returns
no error for a frame that was not shown.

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

To have the Vulkan SDK check the calls, set these two variables in the same PowerShell
window before launch. The program prints what the check finds.

```powershell
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
```

See the [Vulkan clear checks](../../verification/scenarios/clear.md) for
setup, pixel checks and surface failure recovery.

## Errors while closing

`close_window()` waits for the graphics card, frees everything and closes the
window. If the driver cannot confirm that the work is done, the call logs a
reason and keeps the window. Call it again to retry. Drawing a new frame also
retries. If the graphics card was lost, `close_window()` logs that and closes.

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
tile: mrknlib.Texture2D;
tile, error = mrknlib.load_texture(path);
if error return error;
```

The [standalone scene](../../examples/external/scene/main.jai) uses packaged
paths for its texture and font and accepts an optional image path.
[Signal Ridge](../../examples/external/ridge/README.md) loads a JPEG and PNG
from a relocatable package and generates its own mipmapped texture.
