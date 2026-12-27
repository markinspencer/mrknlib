# Verify Vulkan lines and circles on Windows

Use a Windows x64 desktop with one drawable pixel per logical unit.
Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run these commands from the project root in a fresh PowerShell session.

## Capture the grid and overlapping shapes

Keep the [fixture](../fixtures/shapes.jai) visible at its original
400 by 240 size. It closes its window after eight frames.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/shapes.jai -import_dir modules -exe build/shapes.exe
if ($LASTEXITCODE) { throw 'Shape example build failed' }
jaic verification/fixtures/shapes.jai -import_dir modules -exe build/shape-check.exe
if ($LASTEXITCODE) { throw 'Shape fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-19/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'shapes.log'
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'
.\build\shape-check.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern ' draws |pixels matched|^Vulkan |^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
```

Expect a Vulkan device name, a UNORM format, eight matches of 96,000
pixels each, and `PASS Vulkan shapes`. The [capture helper](../fixtures/capture/module.jai)
checks every RGB byte with zero tolerance. Inspect the BMPs in `$run`.
Start at the top left and count from zero.

## Inspect both camera scales

The camera centers world point (0, 0) at (200, 120). The fixture converts
each point with `get_world_to_screen_2d` and scales radii and widths by zoom.
The expected image measures distances at pixel centers in half-pixel
units. The diagonal lines use perpendicular distance and projection
along a 3-4-5 triangle to check both width and flat ends.

| Check | grid.bmp at zoom 1 | zoom.bmp at zoom 2 |
| --- | --- | --- |
| Blue line | Columns 120 to 151, rows 75 to 80 | Columns 40 to 103, rows 30 to 41 |
| Thin green line | Row 159 | Rows 198 and 199 |
| Orange disk on row 120 | Columns 120 to 151 | Columns 40 to 103 |
| Blue ring on row 120 | Columns 160 to 163 and 188 to 191 | Columns 120 to 127 and 176 to 183 |
| Green ring on row 120 | Columns 200 and 231 | Columns 200 to 201 and 262 to 263 |
| Top and right edges | Blue at (232, 0), orange at (399, 78) | Blue at (354, 0), orange at (399, 36) |
| Left and bottom edges | Green at (0, 84), blue at (176, 239) | Green at (0, 50), blue at (152, 239) |
| Blank cell | (216, 160) | (232, 200) |

The two rightmost circles have strokes equal to and greater than the
radius. Check for solid blue and orange centers. The blank cell stays
at background RGB (17, 24, 39). Zero-length lines and circles with
zero radius add no pixels or draws. The same holds for negative,
infinite, or NaN dimensions. A circle stroke of zero, infinity, or NaN
adds nothing either.

## Check strokes that grow outward

A negative stroke of a circle grows outward, as in raylib. `outward.bmp`
has the background everywhere except for these three shapes on row 120.

| Shape | Radius and stroke | Columns |
| --- | --- | --- |
| Blue ring | 24 and -8 | 48 to 55 and 104 to 111 |
| Orange disk | -8 and -40 | 168 to 231 |
| Green disk | 0 and -20 | 300 to 339 |

A fourth circle with radius -40 and stroke -8 must not appear.

## Check painter order

Inspect row 120 in `layers.bmp`. The same translucent sprite appears
below the disk and above the line. Each translucent draw uses alpha
85. Add one third of its RGB to two thirds of the previous RGB.

| Column | Top layer | Expected RGB |
| ---: | --- | --- |
| 30 | Base rectangle | 27, 54, 81 |
| 60 | Sprite | 99, 63, 72 |
| 108 | Disk | 78, 117, 96 |
| 120 | Line | 126, 87, 138 |
| 150 | Sprite over line | 165, 85, 110 |
| 184 | Ring over sprite | 195, 136, 75 |
| 188 | Sprite through ring | 165, 85, 110 |
| 200 | Center rectangle | 74, 222, 128 |

## Compare the reference and batched draws

The first four frames limit each draw to one item. The next four
use the default batch limit. Count native draws between successful
presentations and compare each BMP pair byte for byte.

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
if ($draws -or ($counts -join ',') -ne '13,13,8,3,1,1,5,1') { throw "Unexpected draw counts $counts" }
"Native draws $counts"
foreach ($name in 'grid', 'zoom', 'layers', 'outward') {
    $reference = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name-ref.bmp"
    $batched = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name.bmp"
    if ($reference.Hash -ne $batched.Hash) { throw "Image mismatch for $name" }
    "$name $($batched.Hash)"
}
```

Compare the eight counts with `frame_stats()` in the log. Each grid
has six lines, seven circles, and zero rectangle calls. With default
batching the whole grid fits in one draw. The overlap scene has two
rectangle calls. Expect five batches in this order.

1. Base rectangle
2. Sprite
3. Disk and line
4. Both sprite halves, despite a zero-radius circle between them
5. Ring and center rectangle

## Confirm the check detects a bad stroke

In a disposable copy, find the first `draw_line` call in `draw_grid`.
Change only its thickness from `6 * zoom` to `8 * zoom`. Rebuild and
capture again. Expect exit code 1 and a blue pixel at (120, 74) where
the background belongs. Restore the original fixture, rebuild, and
check that all eight images pass.

## Check the example

Disable the API dump before running the interactive
[example](../../examples/shapes.jai).

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
.\build\shapes.exe > "$run\example.log" 2>&1
if ($LASTEXITCODE) { throw 'Check example.log' }
```

At 640 by 360, check for four teal rings and an orange disk with a
separate orange outline at (536, 104). Press **I**. The middle ring
moves from (320, 212) to (320, 244) and its stroke doubles from four
pixels to eight. The orange disk moves off the right edge. Press **O**
to restore the view and **Escape** to close.

Check both logs for active synchronization and object lifetime validation.
Expect one `vkDestroyInstance` in `shapes.log`. Investigate any warning,
error, or hazard. A timeout, missing validation, or missing capture leaves
verification incomplete. Stop only a hung fixture process you started.
Keep the logs, captures, revision, Windows build, and driver version in
the run folder. Close the session to clear the environment overrides.

## Check triangles, outlines, gradients and curves

The [coverage fixture](../fixtures/shape_coverage.jai) needs no window or graphics
device. It turns the pieces of each shape from `modules/mrknlib/shapes.jai` into
pixels on the CPU and compares them with distances from geometry.

```powershell
jaic verification/fixtures/shape_coverage.jai -import_dir modules -exe build/shape-coverage.exe
if ($LASTEXITCODE) { throw 'Coverage fixture build failed' }
.\build\shape-coverage.exe
if ($LASTEXITCODE) { throw 'Shape coverage check failed' }
```

Expect `PASS shape coverage`. A failure names the call, the pixel and the numbers
of the shape. No pixel may be drawn twice, none may be missing inside and none may
appear outside. The random shapes always start from the same seed.

Then look at every shape in the [gallery](../../examples/shape_gallery.jai).

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic examples/shape_gallery.jai -import_dir modules -exe "build/gallery-$backend.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Gallery build failed for $backend" }
    & ".\build\gallery-$backend.exe"
}
```

Expect seven rows: filled shapes, gradients, one-pixel outlines, outlines that grow
inward, outlines that grow outward, and two rows of curves. Sectors and rings start
on the right and turn clockwise. Look for gaps or darker lines between pieces. Only
the wide loop, the joint of the two arches and very sharp bends may be darker. The
last curve is cut to a square on Vulkan. Direct3D 12 shows it whole, because it
has no clipping yet. Hold the space bar to see the shapes through a turned camera.
