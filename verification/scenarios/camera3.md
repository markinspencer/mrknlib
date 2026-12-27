# Verify the 3D camera on Windows

Use the [3D comparison](geometry.md) to run the same fixture on both
renderers. The commands below show the Vulkan checks.

Use a connected x64 desktop with one drawable pixel per logical unit.
Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Start in a clean checkout. Run these commands from the project root
in one PowerShell session.

## Build the shaders and both programs

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/camera3.jai -import_dir modules -exe build/camera3.exe
if ($LASTEXITCODE) { throw 'Example build failed' }
jaic verification/fixtures/camera3.jai -import_dir modules -exe build/camera3-check.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-27/$(Get-Date -Format yyyyMMdd-HHmmss)"
$exe = (Resolve-Path build/camera3-check.exe).Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
```

## Check a missing shader and retry

Copy the executable, SDL3 and its shader directory into a disposable
package. Keep all manifests for the selected backend and omit only the
named shader. Retry with the original [fixture](../fixtures/camera3.jai) and
complete shaders. Leave the window visible while the fixture resizes and
closes it.

```powershell
$shaderFolder = 'shaders'
$missingShader = 'triangle.frag.spv'
$partial = Join-Path $run.FullName 'missing-package'
New-Item -ItemType Directory -Path "$partial\$shaderFolder" -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath $exe, 'build\SDL3.dll' -Destination $partial -ErrorAction Stop
Get-ChildItem -LiteralPath "build\$shaderFolder" -File |
    Where-Object Name -ne $missingShader |
    Copy-Item -Destination "$partial\$shaderFolder" -ErrorAction Stop
$partialExe = Join-Path $partial (Split-Path $exe -Leaf)
$missingLog = Join-Path $run.FullName 'missing.log'
& $partialExe $run.FullName > $missingLog 2>&1
$diagnostic = Select-String -LiteralPath $missingLog -Pattern "could not load.*$([regex]::Escape($missingShader))"
if ($LASTEXITCODE -ne 1 -or !$diagnostic) { throw "Expected a missing $missingShader error. See $missingLog" }
$diagnostic
& $exe $run.FullName > "$run\camera3-check.log" 2>&1
if ($LASTEXITCODE) { throw 'Check camera3-check.log' }
Get-Content -LiteralPath "$run\camera3-check.log"
```

Expect the first run to name `triangle.frag.spv` in the executable's `shaders` folder and
`tools/build-shaders.ps1`. Look for `ready SDL`, the display scale,
a Vulkan device, four matching images, and `PASS Vulkan 3D camera`
in the second log.

Check that invalid views and vertices fail. Each refused camera has one mistake: no
target, `up` along the view, a `fovy` of NaN, 180 degrees, and an orthographic
height of 0. The fixture compares each error with the
[guide](../../modules/mrknlib/cameras.md#errors-of-the-3d-camera). The first frame
lacks `end_mode_3d()`. Expect a diagnostic naming that call and zero native draws.
In the next frames, a second view with a valid camera, an effect and a rectangle
inside the first view must leave the image intact.
Use the [2D drawing scope checks](scope.md) to verify the rectangle's
direct diagnostic and retry.

## Compare every pixel

Inspect `near-first.bmp`, `far-first.bmp`, and both `resized-` versions.
The [capture helper](../fixtures/capture/module.jai) checks the entire
client area against an independent RGB reference. Use zero tolerance.
Each horizontal edge lies on an integer row boundary. The sloping
edges rise or fall two rows per column. None hits a pixel center.

Count from zero at the top left. Use the following geometric dimensions
before sampling at pixel centers. The first view looks from (4, 2, 1)
toward (0, 2, 1). Positive Y points up and negative Z points right.
The vertical field of view is 90 degrees. At distance `d`, one world
unit spans `height / (2*d)` pixels on either axis.

| Client | Aspect | Projected target | Orange width and height | Blue width and height |
| --- | --- | --- | --- | --- |
| 512 × 256 | 2 | (256, 128) | 64 | 128 |
| 576 × 384 | 1.5 | (288, 192) | 96 | 192 |

- Check that the orange triangle (251, 146, 60) at distance 2 covers
  the center of the blue triangle (56, 120, 248) at distance 4.
  Both triangles point up. Their bounding boxes share the target center.
  Reversing submission order changes only the 16 × 8 tag at (8, 8).
  The tag shows the first triangle's color so a stale frame fails.
- Check the white 12 × 6 rectangle over both triangles. Its top left
  moves from (250, 125) to (282, 189). The tag stays at (8, 8).
- On the left, the teal triangle (45, 212, 191) has a base at distance
  2 and a tip at 0.5. The near plane at 1 cuts each side two thirds
  of the way from base to tip in world space. The projected cut is
  one third of the way up the triangle. Check for a flat top and the
  following exact rows. The background is (17, 24, 39).
- At upper right, check a green front face (74, 222, 128) at distance 2. The
  reversed winding at lower right leaves the background visible. The two
  magenta faces at distances 0.5 and 16 lie outside the range 1 to 8.
  No magenta pixel may appear.
- The second view looks down negative Z from the origin. A yellow
  triangle (255, 216, 72) at distance 1.5 covers the middle of the
  green face.

| Column | Background above cut | Teal rows inclusive | Background below base |
| --- | --- | --- | --- |
| 128 at 512 × 256 | 143 | 144 to 175 | 176 |
| 96 at 576 × 384 | 215 | 216 to 263 | 264 |

## Check that the comparison detects a wrong near plane

In a disposable copy, change only the 1 in the fixture's
`set_clip_planes(1, 8)` to 0.25. Rebuild and run the fixture in that
copy with a new output directory. Expect exit code 1 and magenta at
(127, 33) in `near-first.bmp`. At (128, 140), teal now extends above
the expected cut. Restore the number, rebuild, and check all four
images again.

## Check the example

Run the [example](../../examples/camera3.jai) twice. Keep the original
640 × 360 client size for the first run. Save lossless client captures.

```powershell
.\build\camera3.exe > "$run\escape.log" 2>&1
if ($LASTEXITCODE) { throw 'Check escape.log' }
.\build\camera3.exe > "$run\close.log" 2>&1
if ($LASTEXITCODE) { throw 'Check close.log' }
```

1. Look for a white cross at (320, 180) with 16 × 2 and 2 × 16 bars.
   Pixel (330, 180) must be coral (255, 119, 96). Press Space once.
   The foreground shifts left and that pixel turns teal (41, 181, 170).
   The cross stays fixed. Press Space again to restore coral.
   Press Escape to exit.
2. Resize the second window to 800 × 480. Check the cross at (400, 240)
   and coral at (410, 240). Minimize, restore and compare the same
   points. Close the window with its title bar button.

## Check Space presses between polls

A manual double tap can span two polls. In a disposable checkout,
copy the 640 × 360 example to `verification/fixtures/replay.jai`.
Keep the input queries, camera selection and drawing intact. Follow
the [input fixture](../fixtures/input.jai) to queue each row for the
example's window ID with `SDL_PeepEvents` before one `poll_input_events()`.
Each tap includes key down and key up.

Draw a 4 × 4 tag in the top left with RGB (poll number, 5, 173)
before `end_frame(owner)`. Adapt the [capture helper](../fixtures/capture/module.jai)
in the copy to wait for that tag and save the client image before
advancing to the next row. Keep its window ownership and timeout
checks. Run the entire sequence in one window. Check the cross and
pixel (330, 180) exactly on every rendered frame.

```powershell
jaic verification/fixtures/replay.jai -import_dir modules -exe build/replay.exe
if ($LASTEXITCODE) { throw 'Replay build failed' }
.\build\replay.exe > "$run\replay.log" 2>&1
if ($LASTEXITCODE) { throw 'Check replay.log' }
```

| Poll | Events in one poll | Pixel (330, 180) |
| --- | --- | --- |
| 0 | None | Coral |
| 1 | Two Space taps | Coral |
| 2 | Space down | Teal |
| 3 | Space down with repeat set | Teal |
| 4 | Space up | Teal |
| 5 | Three Space taps | Coral |
| 6 | Escape down | Exit 0 |

## Keep the evidence

```powershell
$scenarioLogs = "$run\missing.log", "$run\camera3-check.log", "$run\escape.log", "$run\close.log", "$run\replay.log"
Select-String -LiteralPath $scenarioLogs -Pattern 'Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD'
```

Check all native logs for active validation, synchronization and
object lifetime checks. Investigate warnings, errors or hazards.
Missing validation, an absent capture or a timeout leaves the check
incomplete. Stop only a process you started if it hangs.

Keep the revision, Windows build, display scale, GPU, driver, commands,
exit codes, logs and images in the run folder. Close the PowerShell
session to clear layer settings.
