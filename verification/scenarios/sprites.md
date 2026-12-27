# Verify Vulkan sprites on Windows

Use a connected Windows x64 desktop with one drawable pixel per logical
unit. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run the commands from the project root in a fresh PowerShell session.
Keep the [fixture](../fixtures/sprites.jai) visible at its original size.
It closes both of its windows.

## Build and capture the frames

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/sprites.jai -import_dir modules -exe build/sprites.exe
if ($LASTEXITCODE) { throw 'Sprite example build failed' }
jaic verification/fixtures/sprites.jai -import_dir modules -exe build/sprite-check.exe
if ($LASTEXITCODE) { throw 'Sprite fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-18/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'sprites.log'
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'

.\build\sprite-check.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern ' draws |^Released|^Rejected|pixels matched|^Vulkan |^PASS|^FAIL|VUID|SYNC-HAZARD'
```

Expect a Vulkan device name, a UNORM format, seven matches of 96,000 pixels
each, and `PASS Vulkan sprites`. The [capture helper](../fixtures/capture/module.jai)
compares the entire client area against expected RGB bytes. Inspect the
BMPs in `$run`. Count from zero at the top left. The background is
(18, 36, 54).

## Compare the images and native draws

The first two frames use a batch limit of one. The next two repeat those
scenes with the default limit. Compare the files byte for byte. Count
Vulkan draw commands up to each presentation and compare them with
`frame_stats()` in the log.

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
if ($draws -or ($counts -join ',') -ne '2,7,1,5,2,1,1') { throw "Unexpected draw counts $counts" }
Select-String -LiteralPath $log -Pattern '^\s+vertexCount:|^vkQueuePresentKHR\('
foreach ($name in 'atlas', 'order') {
    $reference = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name-ref.bmp"
    $batched = Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name.bmp"
    if ($reference.Hash -ne $batched.Hash) { throw "Image mismatch for $name" }
    "$name $($batched.Hash)"
}
```

| Capture | Native draws | Vertices per draw |
| --- | ---: | --- |
| atlas-ref.bmp | 2 | 6, 6 |
| order-ref.bmp | 7 | 6 each |
| atlas.bmp | 1 | 12 |
| order.bmp | 5 | 12, 6, 6, 12, 6 |
| released.bmp | 2 | 6, 6 |
| restart.bmp | 1 | 12 |
| mirrored.bmp | 1 | 36 |

### Inspect atlas sampling

The original 4 by 4 RGBA atlas has a magenta border. Neither rotated
sprite in `atlas.bmp` may contain magenta. Each samples the central
2 by 2 region. Its top row is red and translucent green. Its bottom
row is blue and fully transparent.

- The left sprite turns clockwise by 90 degrees about local point
  (0.5, 1.5), placed at (100, 95). After scaling and rotation, each
  cell spans 40 columns and 60 rows. Check the tinted upper left at
  (80, 65) for (9, 36, 243) and the upper right at (120, 65) for
  (81, 18, 54). At row 125 the left cell shows the background and
  the right cell shows (18, 72, 45).
- The right sprite turns clockwise about (262, 115) with cosine 4/5
  and sine 3/5. The fixture maps pixel centers back onto the original
  55 by 40 cells using integer arithmetic. No center lands on a cell
  boundary. Each visible cell contributes exactly 2,200 pixels. Check
  for sharp edges and no seams.

### Inspect draw order

In `order.bmp`, four overlapping sprites use textures A, A, B, A.
Two rectangles follow, then another sprite from A. Only the first
pair and the two rectangles can combine. Check row 100.

| X | Last draw at the pixel | RGB |
| ---: | --- | --- |
| 40 | First A | 243, 27, 54 |
| 80 | Second A | 180, 90, 45 |
| 120 | B | 192, 78, 93 |
| 160 | A over B | 137, 70, 143 |
| 200 | Opaque rectangle | 246, 183, 27 |
| 230 | Translucent rectangle | 174, 151, 87 |
| 260 | A over both rectangles | 150, 164, 75 |

Use straight alpha. Alpha 85 contributes one third of the source
and two thirds of the destination. Drawing B after the next A would
change x 160 to (158, 70, 137). At x 260 the texture alpha of 85 and
tint alpha of 153 give an effective alpha of 51. One fifth of
(54, 216, 27) plus four fifths of (174, 151, 87) gives the final RGB.
The fixture needs no rounding tolerance.

## Check texture lifetime and recovery

1. In `sprites.log`, record the first `vkCmdCopyBufferToImage` destination.
   Find `Released queued atlas` before the replacement upload and the
   fifth presentation. The original ID must fail immediately and after
   the upload. An offscreen sprite at x 400 must succeed without
   adding a draw. In `released.bmp`, the clipped atlas still occupies
   columns 0 through 59 at rows 40 through 119. Expect the replacement
   color (24, 223, 199) in columns 120 through 279 on the same rows.
2. Find the fence on the submission with those two draws. Check that
   a successful `vkWaitForFences` with `waitAll` set to 1 includes that
   fence before `vkDestroyImage` frees the first image. An earlier
   wait for the upload does not establish this.
3. The fixture closes the first window with an unsubmitted sprite and
   reopens it. Check for rejection of a stale texture, of source rectangles,
   positions, sizes, origins and angles that are not finite, and of overflow.
   Direct3D 12 must also reject a source outside the texture, even with a
   forged texture width. On Vulkan it [repeats](texture-images.md#filter-and-wrap).
   In `restart.bmp`, expect the full 4 by 4 atlas at
   (200, 120) and two 64 by 64 cells starting at (136, 148).

## Check the returned diagnostics

In `restart.bmp`, the first sprite uses only texture and position.
The fixture draws a stale texture and a region that starts at NaN
between that sprite and the compatible atlas draw. Check the diagnostic
returned by each call. The first asks for a live texture and
the second for a source rectangle with finite numbers. Both accepted sprites
still share one native draw of 12 vertices. Compare the full image
against its expected pixels.

The helper returns the stale texture diagnostic to its caller. Check
that it survives the invalid region draw, a successful sprite draw
and a successful text draw. The fixture calls `copy_string(diagnostic)`
with a persistent allocator active before resetting temporary storage.
It then checks the retained string.
Expect `Retained sprite diagnostic after reset` in the log.

The [target fixture](targets.md#check-rejection-resize-and-release)
checks the active render target diagnostic and verifies that rejected
feedback leaves the adjacent batch and target pixels intact.

## Check mirrored and empty sizes

`mirrored.bmp` shows the central 2 by 2 region four times in the rows 40 to 79,
starting at the columns 20, 120, 220 and 320. The first is mirrored from left to
right, the second from top to bottom and the third both ways, because their
sources have a negative width or height. The fourth has a negative destination
size and looks the same as with a positive one. Two sprites below with a width or height
of 0 draw nothing and report no error.

## Check the example with a missing shader and retry

Disable the API dump before running the interactive
[example](../../examples/sprites.jai). Copy the executable, SDL3 and its shader
directory into a disposable package. Omit only the sprite fragment shader
and keep all manifests for the selected backend. Copy the BMP into the
package at the path the example opens relative to its working directory.

```powershell
$exe = (Resolve-Path build/sprites.exe).Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$shaderFolder = 'shaders'
$missingShader = 'sprite.frag.spv'
$partial = Join-Path $run.FullName 'missing-package'
New-Item -ItemType Directory -Path "$partial\$shaderFolder" -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath $exe, 'build\SDL3.dll' -Destination $partial -ErrorAction Stop
Get-ChildItem -LiteralPath "build\$shaderFolder" -File |
    Where-Object Name -ne $missingShader |
    Copy-Item -Destination "$partial\$shaderFolder" -ErrorAction Stop
$partialExe = Join-Path $partial (Split-Path $exe -Leaf)
$missingLog = Join-Path $run.FullName 'missing-fragment.log'
New-Item -ItemType Directory -Path "$partial\verification\fixtures" -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath verification\fixtures\texture.bmp -Destination "$partial\verification\fixtures" -ErrorAction Stop
Push-Location -LiteralPath $partial
try {
    & $partialExe > $missingLog 2>&1
    $diagnostic = Select-String -LiteralPath $missingLog -Pattern "could not load.*$([regex]::Escape($missingShader))"
    if ($LASTEXITCODE -ne 1 -or !$diagnostic) { throw "Expected a missing $missingShader error. See $missingLog" }
    $diagnostic
} finally {
    Pop-Location
}
```

Expect the diagnostic to name `sprite.frag.spv` in the executable's `shaders` folder and
`tools/build-shaders.ps1`. Retry with the original executable from the
project root. Inspect the window and close it with the close button.

```powershell
& $exe > "$run\example.log" 2>&1
if ($LASTEXITCODE) { throw 'Check example.log' }
$scenarioLogs = "$run\sprites.log", "$run\missing-fragment.log", "$run\example.log"
Select-String -LiteralPath $scenarioLogs -Pattern 'Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|vkDestroyInstance'
```

Expect a 640 by 360 client area. The left image shows the full
[3 by 2 BMP](../fixtures/texture.bmp). The red cell at (112, 148)
has RGB (255, 17, 3). On the right, the rotated 2 by 2 region has
RGB (128, 17, 3) at (496, 148). At (496, 212) the transparent cell
shows the background (17, 24, 39). Expect exit code 0.

Check for active synchronization and object lifetime validation on
every instance. Expect two `vkDestroyInstance` calls in `sprites.log`.
Investigate warnings, errors, and hazards. Missing validation, a timeout,
or a missing capture leaves verification incomplete. If a program hangs,
stop only that process. Keep the logs, captures, revision, Windows build,
and driver version in `$run`. Close the session to clear the overrides.
