# Verify render targets on Windows

Use a connected Windows x64 desktop with one drawable pixel per logical
unit. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run the commands from the project root in one fresh PowerShell session.
Keep the [fixture](../fixtures/targets.jai) visible at 320 by 160 until it closes.

## Capture the targets and window

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/targets.jai -import_dir modules -exe build/target-check.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-22/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'targets.log'
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'

.\build\target-check.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^Vulkan |^rectangles |^Rejected|^Released|^Resized|pixels matched|texels matched|^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
```

Expect `PASS Vulkan targets`, a Vulkan device name and a UNORM format.
The fixture compares every RGBA byte in four GPU readbacks. Each
`.rgba` file contains 8 by 6 texels, top row first, without padding.
The [capture helper](../fixtures/capture/module.jai) checks all 51,200
window pixels in each of eight BMPs. Both checks use zero tolerance.

## Inspect orientation and state

Open `scene.bmp`. Count from zero at the upper left. The first target
starts at (16, 32). Each texel covers 16 by 16 pixels. The fixture
also draws that target into a second one with an opaque background.
The second appears at (192, 96) with 12 by 8 pixels per texel.

| First target texel | First image pixel | Second image pixel | Expected RGB in both |
| --- | --- | --- | --- |
| 0, 0 | 16, 32 | 192, 96 | 240, 48, 48 |
| 7, 0 | 143, 32 | 287, 96 | 48, 208, 112 |
| 0, 5 | 16, 127 | 192, 143 | 72, 128, 232 |
| 7, 5 | 143, 127 | 287, 143 | 252, 216, 72 |
| 0, 2 | 16, 64 | 192, 112 | 50, 110, 252 |

Check the disk at texel (3, 1). Its straight RGBA is (243, 81, 54, 85).
On a transparent clear, `first.rgba` stores (81, 27, 18, 85). Add two
thirds of the background RGB to that stored RGB. Pixel (64, 48) over
(18, 36, 54) must be (93, 51, 54). In `second.rgba`, expect
(97, 51, 50, 255) over (24, 36, 48). Check the same RGB at (228, 104).
Applying alpha twice would give (43, 33, 38) there.

The window tint affects the left background before the target starts.
Inside the target, only the horizontal line uses an effect. After
`end_texture_mode()`, the window tint must return for the sprite at (192, 32)
and disk at (264, 48). Expect (120, 48, 12) and (118, 104, 16).
The final untinted line reaches the right edge at (319, 80) with
RGB (120, 200, 248).

## Check rejection, resize and release

1. The first frame ends with an open target. Expect a diagnostic naming
   `end_texture_mode`, zero recorded draws and an unreadable new target.
   A fresh frame must succeed. Check `Rejected feedback` in the log.
   Sampling the [active target](../../modules/mrknlib/textures.md#render-textures)
   must fail with an immediate diagnostic asking the caller to call
   `end_texture_mode()`. Check it with a copy that changes dimensions and
   after an earlier frame wrote the image. In the scene, rejected
   feedback between two compatible rectangles leaves their native
   batch and the target bytes unchanged.
2. Inspect rows 0 through 95 of `resized.bmp`. Columns 0 through 127
   show the previous image. After a clear without draws, columns 128
   through 223 show cyan (54, 210, 234). The new 4 by 3 target fills
   the right side with orange (228, 108, 24). Its blue corner starts
   at (272, 32). The earlier composition spans rows 112 through 159.
3. The fixture resizes the first target and releases its replacement
   before `end_frame(owner)`. Both old IDs must fail immediately. After
   submission it resizes the second target at the same size on the
   first run and releases it on the second. Check `Rejected stale target`
   for each old ID. In `ordinary.bmp`, expect a yellow 32 by 32 square
   at (288, 128) on blue (36, 72, 108).

4. An ordinary texture inside a `RenderTexture2D` must survive
   `unload_render_texture`, which returns `false`. `target.depth` must have the
   size of its render texture, a number that no other texture gets, and the same
   lifetime. Reading and unloading it must return `false` and name the
   reason. The [3D view scenario](views-3d.md) covers its picture. Check `Depth handles` in the log.
5. The last three frames draw into a target before the frame starts and into
   another one inside it, with `begin_drawing`, `begin_frame` and `draw_frame`.
   Before the first target, between the two passes and after the second one,
   rectangles, textures, text, `clear_background`, `begin_effect` and `begin_mode_3d`
   must fail with `Call begin_drawing() before`. `begin_drawing.bmp`,
   `begin_frame.bmp` and `draw_frame.bmp` show a red, a green, a blue and a
   yellow column, each 80 by 120, over blue (36, 72, 108).

## Compare batches and check GPU lifetime

Compare the first two presented frames at batch limit 1 with the next
two at the default limit. Only the three rectangles and disk in the
first target combine. Compare `frame_stats()` with the native draws up to
each successful presentation.

```powershell
$draws = 0
$counts = foreach ($line in Get-Content -LiteralPath $log) {
    if ($line -match '^vkCmdDraw\w*\(') { $draws++ }
    if ($line -match '^vkQueuePresentKHR\(') {
        if ($line -notmatch 'VK_SUCCESS') { throw $line }
        $draws
        $draws = 0
    }
}
if ($draws -or ($counts -join ',') -ne '13,5,10,5,2,5,5,5') { throw "Unexpected draw counts $counts" }
foreach ($name in 'scene.bmp', 'resized.bmp', 'first.rgba', 'second.rgba') {
    $ref = $name.Replace('.', '-ref.')
    $reference = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$ref"
    $batched = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name"
    if ($reference.Hash -ne $batched.Hash) { throw "Image mismatch for $name" }
    "$name $($batched.Hash)"
}
```

In `targets.log`, identify the 8 by 6 and 4 by 3 images by extent and
`pImage` in `vkCreateImage`. For each five-draw frame, record the
`vkQueueSubmit` fence. Before `vkDestroyImage` frees those images,
check that a later successful `vkWaitForFences` includes that fence with
`waitAll` set to 1. On the second run, `Released submitted target` must
precede that wait. Match the submission even when Vulkan reuses a fence.

## Inspect the example

Turn off the API dump before running the [sunset example](../../README.md#draw-into-a-texture).

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
jaic examples/targets.jai -import_dir modules -exe build/targets.exe
if ($LASTEXITCODE) { throw 'Example build failed' }
.\build\targets.exe > "$run\example.log" 2>&1
if ($LASTEXITCODE) { throw 'Check example.log' }
```

Expect two views of the same sunset at (48, 128) and (208, 32).
Check for a lighthouse on the left and the sun on the right in each
view. Enlarge the window, minimize and restore it. Both views must
stay at the same positions and scales. Close the window.

On Direct3D 12 the debug layer prints warning 820 once per frame of this
example. The warning is a performance hint about clearing a render target
that was created without a clear color. The captures must still match.

Check both logs for active synchronization and object lifetime
validation. Investigate any other warning, error or hazard. A missing
capture, inactive layer or timeout leaves the check open. Stop only
a hung process you started. Keep the logs, images, revision, Windows
build and driver version in `$run`. Close the PowerShell session to
clear the environment overrides.
