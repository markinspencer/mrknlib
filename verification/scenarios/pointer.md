# Verify the pointer example on Windows

Use a connected Windows x64 desktop with a
[supported Vulkan device](../../modules/mrknlib/README.md#clearing-and-presenting-a-frame).
Start with a clean checkout. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run the commands in one fresh PowerShell session from the project root.

## Build the example

Read [pointer.jai](../../examples/pointer.jai). Check that one loop handles
input and drawing through `mrknlib`. Reject SDL or Vulkan imports, native
handles, counters or stress tests in the example.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/pointer.jai -import_dir modules -exe build/pointer.exe
if ($LASTEXITCODE) { throw 'Pointer build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-12/$(Get-Date -Format yyyyMMdd-HHmmss)"
$exe = (Resolve-Path build/pointer.exe).Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
```

## Check a missing shader and retry

Copy the executable, SDL3 and its shader directory into a disposable
package. Keep all manifests for the selected backend and omit only the
named shader.

```powershell
$shaderFolder = 'shaders'
$missingShader = 'rectangle.vert.spv'
$partial = Join-Path $run.FullName 'missing-package'
New-Item -ItemType Directory -Path "$partial\$shaderFolder" -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath $exe, 'build\SDL3.dll' -Destination $partial -ErrorAction Stop
Get-ChildItem -LiteralPath "build\$shaderFolder" -File |
    Where-Object Name -ne $missingShader |
    Copy-Item -Destination "$partial\$shaderFolder" -ErrorAction Stop
$partialExe = Join-Path $partial (Split-Path $exe -Leaf)
$missingLog = Join-Path $run.FullName 'missing.log'
& $partialExe > $missingLog 2>&1
$diagnostic = Select-String -LiteralPath $missingLog -Pattern "could not load.*$([regex]::Escape($missingShader))"
if ($LASTEXITCODE -ne 1 -or !$diagnostic) { throw "Expected a missing $missingShader error. See $missingLog" }
$diagnostic
```

Expect the window to close and the message to name
`rectangle.vert.spv` in the executable's `shaders` folder and `tools/build-shaders.ps1`.
Retry with the original executable and complete shader directory. Keep the
window open for the next checks.

```powershell
& $exe > "$run\escape.log" 2>&1
$LASTEXITCODE
```

## Check the rendered rectangle

Look for **mrknlib pointer** with a 640 by 360 client area in logical
units. Count from zero at the top left, excluding the title bar and borders.
Save lossless captures of the client area in `$run` as you go.

1. Move the pointer inside the window. Expect a blue rectangle with RGB
   (56, 189, 248) on a background of (17, 24, 39). Check that the rectangle
   stays centered on the pointer tip and leaves no trail.
2. At one pixel per unit, a pointer at (120, 90) puts the rectangle in
   columns 88 through 151 and rows 70 through 109. Move near the top left.
   At (8, 7), only a 40 by 27 patch in that corner stays blue.
3. Press the left button away from the edges. Expect orange (251, 146, 60)
   immediately. Drag across the window for several frames and release.
   The rectangle must stay orange throughout. Click again to return to blue.
4. Enlarge the window and repeat the movement and clicks in the new area.
   Minimize the window, restore it and repeat. Expect the same 64 by 40
   logical units and one color change per press.
5. If a display uses a scale other than 100%, repeat there. Check the
   same centering. At the original size, the rectangle spans one tenth of
   the client width and one ninth of its height. Record the display scale
   and any unavailable coverage.

## Check both exits

With the example focused, press Escape. Expect the window to close and
PowerShell to report `0`. Launch it again and click the title bar's
**Close** button. Expect the same result.

```powershell
& $exe > "$run\close.log" 2>&1
$LASTEXITCODE
$scenarioLogs = "$run\missing.log", "$run\escape.log", "$run\close.log"
Select-String -LiteralPath $scenarioLogs -Pattern 'Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD'
```

## Check clicks between polls

Run the [input fixture](input.md) to check exact press counts. Then check
the rendered colors with a disposable copy of [pointer.jai](../../examples/pointer.jai).
Two complete clicks in one poll must restore the starting color. A manual
double-click can span two polls and miss this regression.

1. Name the copy `verification/fixtures/replay.jai`.
   Keep the example's input queries, color selection and drawing intact.
   Follow the [input fixture](../fixtures/input.jai) to filter live events
   and queue events for the copy's window ID with `SDL_PeepEvents`.
   Keep the client at 640 by 360.
2. Run the rows below in order without resetting the color. Before each
   `poll_events()`, queue the entire row. For zero clicks, queue only
   a motion to the final position. For each click, queue a left button
   down and up at the same position. Place the last click at the listed
   position. Use (140, 88), (160, 96) and (180, 104) in order for any
   earlier clicks in that row.
3. After each successful `end_frame(owner)`, use
   [`capture.check_image`](../fixtures/capture/module.jai) to save the client
   image. Compare every pixel against the listed center and fill, the
   64 by 40 rectangle and the background. Advance only after a match.
4. Queue Escape for that window after the last row.

Build and run the instrumented copy from the project root. Expect all
ten images to match and the process to exit with code `0`.

```powershell
jaic verification/fixtures/replay.jai -import_dir modules -exe build/replay.exe
if ($LASTEXITCODE) { throw 'Replay build failed' }
.\build\replay.exe > "$run\replay.log" 2>&1
$LASTEXITCODE
```

| Clicks before one poll | Final position | Expected fill |
| --- | --- | --- |
| 0 | (120, 90) | Blue |
| 1 | (340, 160) | Orange |
| 1 | (280, 170) | Blue |
| 2 | (455, 228) | Blue |
| 4 | (8, 7) | Blue |
| 3 | (366, 147) | Orange |
| 0 | (197, 258) | Orange |
| 2 | (506, 119) | Orange |
| 4 | (632, 353) | Orange |
| 3 | (141, 275) | Blue |

At one pixel per unit, the first two-click row must show blue across
columns 423 through 486 and rows 208 through 247. Orange there indicates
a missed color change even if the pointer position is correct.

## Keep the evidence

Check all three example logs and the replay log for active validation,
synchronization and object lifetime checks. Investigate any warnings,
validation errors or hazards. If the example hangs, stop only that process.
Close the PowerShell session to clear the layer settings.

Keep the logs and captures of both colors, a drag, resize, restore and
queued clicks in `$run`. Record the revision, commands, exit codes,
Windows build, GPU, driver, input positions and observed pixels.
