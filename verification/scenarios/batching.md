# Verify Vulkan rectangle batching on Windows

Use a connected Windows x64 desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Start a fresh PowerShell session in the project root. Leave the fixture
window visible at its original size until it closes.

## Run the same scenes with and without batching

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/batching.jai -import_dir modules -exe build/batching.exe
if ($LASTEXITCODE) { throw 'Batching fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-11/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'batching.log'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
.\build\batching.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern ' calls |pixels matched|^Vulkan |^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|vkDestroyInstance'
```

Expect a Vulkan device name, a UNORM format, seven matches of 96,000
pixels each, and `PASS Vulkan rectangle batching`. The
[fixture](../fixtures/batching.jai) checks that `begin_frame` rejects a
negative limit. It then submits the reference frames with a limit of one.
Each subsequent frame differs from the previous one so a stale image
cannot pass the next check.

## Count the native draws

Compare the `frame_stats()` lines with this table. The fixture also checks
that the previous frame's counts stay visible during the next frame
and that closing the window clears the counts.

| Image | Rectangle limit per draw | Calls | Native draws |
| --- | --- | ---: | ---: |
| single-ref.bmp | 1 | 1 | 1 |
| grid-ref.bmp | 1 | 1,000 | 1,000 |
| split-ref.bmp | 1 | 5 | 5 |
| single.bmp | Default | 1 | 1 |
| grid.bmp | Default | 1,000 | 1 |
| split.bmp | 2 | 5 | 3 |
| culled.bmp | Default | 1 | 0 |

Count draw commands in the Vulkan trace up to each presentation.
Run this check in the same PowerShell session.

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
if ($draws -or ($counts -join ',') -ne '1,1000,5,1,1,3,0') { throw "Unexpected draw counts $counts" }
Select-String -LiteralPath $log -Pattern '^\s+(vertexCount|firstVertex):' | Select-Object -Last 10
```

With six vertices per rectangle, expect 6 vertices for the single tile
and 6,000 for the grid. In the split frame, check for 12, 12, and 6
vertices starting at offsets 0, 12, and 24. These draws contain 2, 2,
and 1 rectangle respectively. Fewer draws alone do not establish a speedup.

## Compare the images

Compare each BMP with its unbatched reference. Inspect all seven images
in `$run`. The [capture helper](../fixtures/capture/module.jai) checks the
400 by 240 client area of this process against the expected RGB values.
It reports the first mismatched pixel if the image still differs after
five seconds.

```powershell
foreach ($name in 'single', 'grid', 'split') {
    $reference = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name-ref.bmp"
    $batched = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name.bmp"
    if ($reference.Hash -ne $batched.Hash) { throw "Image mismatch for $name" }
    "$name $($batched.Hash)"
}
```

Count from zero at the top left. Expect RGB (12, 16, 32) outside the
rectangles.

- In `single.bmp`, look for one blue tile at (1, 8) with RGB (20, 24, 222).
- In `grid.bmp`, expect 40 columns and 25 rows of 8 by 7 tiles. Column
  `c` and row `r` start at `(1 + 10c, 8 + 9r)` with RGB
  `(20 + 5c, 24 + 9r, 222 - c - 2r)`. Check the last tile at
  (391, 224) for RGB (215, 240, 135).
- In `split.bmp`, check the colors below along row 100. Rectangles 3 and 5
  each place an overlay with alpha 85 over the previous batch. The fourth
  rectangle covers part of the first overlay, starting at x 160.
- In `culled.bmp`, expect only the background. The submitted rectangle
  starts at x 400, outside the window. Any remaining geometry fails the check.

| Inclusive x range at y 100 | Visible region | RGB |
| --- | --- | --- |
| 40 to 79 and 310 to 359 | Blue base | 24, 84, 180 |
| 80 to 99 | Red rectangle | 222, 60, 36 |
| 100 to 159 | First overlay on red | 162, 120, 96 |
| 160 to 189 and 280 to 309 | Green rectangle | 30, 180, 99 |
| 190 to 279 | Second overlay on green | 100, 132, 133 |

## Keep the evidence

Check `batching.log` for `Current Validation Enabled`, `Synchronization`,
`Object lifetime`, and `vkDestroyInstance`. Inspect the log for warnings,
errors, and synchronization hazards. Missing trace or validation evidence,
a timeout, or a missing image leaves verification incomplete. If the fixture
hangs, stop only that process. Keep the log, images, revision, Windows build,
and driver version in the [run folder](../README.md#add-a-product-scenario).
Close the PowerShell session to clear the layer overrides.
