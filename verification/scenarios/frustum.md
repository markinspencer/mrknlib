# Verify frustum culling on Windows

Use the [3D comparison](geometry.md) to run the same fixture on both
renderers. The commands below show the Vulkan checks.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Start in a disposable checkout in a fresh PowerShell session.

## Capture the camera path

Run from the project root. Leave the [fixture](../fixtures/frustum.jai)
visible until it closes. It draws the same five groups at four camera
poses with `draw_mesh_instances`, then repeats the path with
`draw_mesh_instances_in_view`.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/frustum.jai -import_dir modules -exe build/frustum.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-33/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'frustum.log'
$env:VK_LOADER_LAYERS_DISABLE = $null
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
.\build\frustum.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^ready|^Vulkan |pixels matched|^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
foreach ($view in 'left','center','right','rolled') {
    if ((Get-FileHash "$run\off-$view.bmp").Hash -ne (Get-FileHash "$run\on-$view.bmp").Hash) {
        throw "Images differ for $view"
    }
}
```

Expect `ready`, a Vulkan device, eight exact matches of 65,536 RGB
pixels each, and `PASS Vulkan frustum`. Confirm synchronization and
object lifetime validation ran through shutdown. Investigate every
warning, error, or hazard.

Inspect both images for each pose. The camera looks down negative Z
with a 90-degree vertical field. Its X coordinate moves from -8 to 0
to 8. It returns to 0 with positive X up. In that last image, a pixel
at (x, y) in the center view moves to (y, 255 - x).
Count from zero at the top left.

| Center view | Expected result |
| --- | --- |
| Left and right edges | Orange at columns 0 and 255 on rows 88 to 103 |
| Top and bottom edges | Blue at rows 0 and 255 on columns 152 to 167 |
| Near and far cuts | Orange on row 48 and blue on row 208, both at columns 104 to 151 |
| Near contact | Gold at (64, 64) |
| Far contact | Gold on rows 228 to 235 at columns 124 to 131 |
| Panel crossing the eye | Green trapezoid on rows 160 to 191 |
| Grid and equal-depth overlap | A 2 by 2 gap at (94, 96), teal at (180, 128) over the purple drawn before it, purple at (192, 128) |

At distance `d`, one world unit spans `128/d` pixels. The upper
orange panel at Y = 40 reaches distance 65. The near plane at 64
leaves one row. The lower blue panel at Y = -160 starts at distance
252. The far plane at 256 leaves one row. The green panel extends
from 64 units behind the eye to 128 in front. The reflected and
collapsed panels at the center cover no pixels.

## Check every indexed draw

Use the same log. An object touching a side can cover zero pixels.
Check the Vulkan instance counts to catch a missing contact.

```powershell
$all = '7,6,6,3,1024,1024,1'
$shifted = '1,5,5,3,1024,1'
$center = '6,6,3,1024,1'
$expected = $all,$all,$all,$all,$shifted,$center,$shifted,$center
$frame = 0
$counts = @()
foreach ($line in Get-Content -LiteralPath $log) {
    if ($line -match '^\s+instanceCount:.* = (\d+)$') { $counts += $Matches[1] }
    if ($line -match '^vkQueuePresentKHR\(') {
        $actual = $counts -join ','
        "Frame $frame submitted $actual"
        if ($actual -ne $expected[$frame]) { throw "Expected $($expected[$frame])" }
        $counts = @()
        $frame++
    }
}
if ($frame -ne 8 -or $counts.Count) { throw 'Incomplete trace' }
```

Each reference frame submits 2,071 instances. With culling, expect
1,040 in the center and rolled views, and 1,039 in each shifted view.
At center, the first group of seven lies outside and makes no draw.
The next two draws retain all six contacts and all six slivers.
The fourth group submits three, including the panel that crosses the eye.
Moving left or right brings a pink panel into view and loses one
contact and one sliver on the opposite side.

The last call alternates 1,025 visible instances with 1,024 behind the
eye. After culling, the first draw ends with a rotated teal panel and
the next starts with purple. Teal must win the tie across that split.

## Challenge the checks

In the disposable fixture, try each change separately. Rebuild and run
in a new output folder each time. Restore the original after each trial.

- Before `for view: path`, insert `if cull slivers[4] = outside[6];`.
  Expect exit 1 and background instead of orange at (120, 48) in
  `on-left.bmp`.
- Replace `draw_mesh_instances_in_view` with `draw_mesh_instances`.
  Expect exit 1 and seven draws instead of six for the first culled view.
- Before `for view: path`, insert `if cull touches[5] = outside[6];`.
  Expect matching images and exit 0. The trace check must fail on
  frame 4 with `1,4,5,3,1024,1`.

Rebuild the original and repeat both checks. Keep the revision, OS,
device, driver, commands, logs, and captures locally. Stop only a
fixture you started if it hangs. Close the session to clear layer
settings. Run the [benchmark](benchmark.md) separately for timing.
