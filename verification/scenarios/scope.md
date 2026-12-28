# Verify 2D drawing scopes on Windows

Use one Windows x64 desktop at 100% scale. Follow the
[Jacket and graphics setup](../../README.md#set-up-window-and-graphics-tools)
and the [R2 Vulkan checklist](release-2.md). Run Vulkan and Direct3D 12
serially when the shared 2D code changes.

## Capture both renderers

Run from the repository root in PowerShell. Leave the fixture windows
at their initial size. Each closes after six captures.

```powershell
$ErrorActionPreference = 'Stop'
$run = New-Item -ItemType Directory -Force "verification/runs/issue-77/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/scope-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/scope.jai -import_dir modules -exe "$package/scope-check.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Scope fixture build failed for $backend" }
    & { $ErrorActionPreference = 'Continue'; & "$package/scope-check.exe" $output.FullName > "$output/scene.log" 2>&1 }
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS drawing scopes$')) {
        throw "Check $output/scene.log"
    }
}
```

The [fixture](../fixtures/scope.jai) compares every pixel with an independent
reference at 128 by 96. Inspect the six images and compare each pair across
renderers. Compare the reference with the misplaced image, the corrected image
with the cancelled image, and the batched image with the unbatched image.
Require an exact RGB match for each pair.

- Expect the same black image for `reference.bmp` and `misplaced.bmp`.
  Look for a diagnostic naming each rectangle, line, circle, outline,
  sprite, text or default text call and directing the caller to `end_mode_3d()`.
- In `corrected.bmp`, pixels in columns 8 through 19 and rows 12 through
  17 are white. The other 12,216 pixels stay black. The clipped draws
  return success with an empty diagnostic and add zero vertices.
- After cancellation, the previous 72 white pixels persist. Before a
  frame and after cancellation, each rejected draw directs the caller
  to `begin_drawing()`. The fixture retains two distinct diagnostics
  using a persistent allocator and checks them after a temporary
  storage reset.
- The next ready frame covers the red rectangle with the green line,
  then the blue sprite, then the white rectangle. Compare all pixels
  in `batched.bmp` and `unbatched.bmp`.

## Compare native work

On Vulkan, use the API dump. On Direct3D 12, follow the
[native drawing check](drawing.md#count-draws-at-the-native-commands)
in a second disposable build. Log the arguments at
`ID3D12GraphicsCommandList_DrawInstanced`, the command submission at
`ID3D12CommandQueue_ExecuteCommandLists`, and the result of
`IDXGISwapChain_Present`. Verify its captures match the uninstrumented
ones before interpreting its trace.

Use the `BEGIN` and `END` markers in `scene.log`. Count successful
presentations and check each native draw has one instance. The
cancelled and before-frame ranges also have zero submissions.

| Range | Presents | Vertices per draw, in order | Rectangle calls | Native draws reported |
| --- | ---: | --- | ---: | ---: |
| Before frame | 0 | None | 0 | 0 |
| Reference | 1 | None | 0 | 0 |
| Misplaced | 1 | None | 1 | 0 |
| Corrected | 1 | 6 | 2 | 1 |
| Cancelled | 0 | None | 1 | 0 |
| Batched | 1 | 12, 6, 6 | 3 | 3 |
| Unbatched | 1 | 6, 6, 6, 6 | 3 | 4 |

Check Vulkan validation and Direct3D 12 diagnostics through shutdown.
Record unavailable layers and investigate warnings, errors and unfinished
fences. Keep the revision, commands, logs and images in the run folder.
Close the PowerShell session to clear the layer overrides.

## Run the overlay example

Use the packages from the capture step. Disable the Vulkan API dump for
this interactive example. Run the same commands with `$backend = 'd3d12'`
to use Direct3D 12.

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$backend = 'vulkan'
$package = "build/scope-$backend"
jaic examples/scope.jai -import_dir modules -exe "$package/scope.exe" - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw "Scope example build failed for $backend" }
& "$package/scope.exe"
if ($LASTEXITCODE) { throw "Scope example failed for $backend" }
```

Expect a blue triangle on black and a 12 by 6 white rectangle at (8, 12).
Save the client image and close the window with Escape or its close button.
In a disposable copy of the [example](../../examples/scope.jai), move the
rectangle draw and its error check above `end_mode_3d()`. Rebuild and run.
Expect exit code 1 and `Call end_mode_3d() before draw_rectangle().` in the log.
This copy exits before its first frame ends. It creates no renderer, so expect
no Vulkan validation or Direct3D 12 debug layer output.

For the reader check, give the misplaced version and the
[public API guide](../../modules/mrknlib/README.md#draw-a-frame)
to a fresh reader. Record the error they observe, where they move the
draw, and whether the rectangle appears in the repaired program.
