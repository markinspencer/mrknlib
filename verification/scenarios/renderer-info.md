# Verify typed renderer information on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and the [graphics setup](../../README.md#set-up-window-and-graphics-tools).
Use a connected Windows x64 desktop and leave the fixture windows visible.

## Inspect the overlay

Build the same public caller with each backend. Run from the project root
with the bundled bitmap font.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic examples/external/overlay/main.jai -import_dir modules -exe "build/overlay-$backend.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Overlay build failed for $backend" }
    & ".\build\overlay-$backend.exe" assets/fonts/6x13.bdf
    if ($LASTEXITCODE) { throw "Overlay failed for $backend" }
}
```

Before drawing, the program prints the selected backend and
`(no active swapchain)`. On screen, inspect the backend, adapter, format
and pixel extent. Compare them with the native records from the next check.
The last-frame draw count updates after rendering begins. Resize and restore
the window and confirm that the displayed extent updates. Close the window
to continue to the other renderer. Save a client-area capture for each API.

## Compare lifecycle and native diagnostics

From the project root, run the probe with a new output directory. Use the
[verification Python environment](../README.md#check-the-task-board)
if one is already set up. Vulkan requires the Khronos validation layer and
the shader tools from the graphics setup above.

```powershell
$run = "verification/runs/renderer-info-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/renderer_info.py $run
if ($LASTEXITCODE) { throw 'Renderer information verification failed' }
```

The script builds both APIs in disposable copies. The probe interrupts the
first swapchain setup after creating a device and retries in the same window.
It compares typed results with the successful Vulkan swapchain create info
and physical device properties, and with the Direct3D 12 swapchain
descriptor and adapter name. Creation and fence calls are traced. Confirm
that each `RESULT` line follows its `QUERY` line without any traced native
calls between them. Use the [frame colors](frames.md#check-the-visible-frames)
to inspect the visible frames after resize, minimize and restore.

Expect `active false`, format `NONE`, extent `0x0` and an empty device name
before the first swapchain, after the injected failure and after shutdown.
While drawing, expect the actual swapchain format and dimensions. The
old extent remains visible in the query before a resize is presented and
during minimize, including after skipped draws. The new extent appears
after drawing at the new size.

In the Vulkan expiry probe, two simulated out-of-date acquisitions leave
the last blue frame visible. The query reports Vulkan, `active false`,
format `NONE`, extent `0x0` and an empty device name. On the next draw, the
probe marks a successful native acquisition as suboptimal. The frame
appears orange and the query reports active metadata.

The probe also simulates an out-of-date result after native presentation
and fence tracking. Check for inactive metadata and a skipped frame
result. The next frame recreates the swapchain, reports active metadata
and draws the submitted offscreen target. Its pixels must match
RGB `[39, 170, 99]`. Find the log and captures in `expiry/`.

In the renamed copies, human-readable logs must show the replacement
label. The usual backend argument must still pass and both clear colors
must match. The opposite backend argument must still fail. This checks
selection and assertions with a display label that matches neither backend.

Keep the revision, compiler and driver versions, commands, exact exit codes,
logs and captures. Inspect the validation and shutdown logs for driver or
lifetime errors. Record if the Direct3D 12 debug layer is unavailable.
