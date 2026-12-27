# Verify the 2D camera on Windows

Use a connected Windows x64 desktop with one drawable pixel per logical
unit for the fixture. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Start in a clean checkout. Run these commands from the project root in
one fresh PowerShell session.

Allow an absolute error of 0.0001 per coordinate for the conversions
below. Compare rendered RGB values and pixel bounds exactly. Count
coordinates from the top left of the client area, with Y increasing down.

## Build the shaders and both programs

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/camera.jai -import_dir modules -exe build/camera.exe
if ($LASTEXITCODE) { throw 'Camera example build failed' }
jaic verification/fixtures/camera.jai -import_dir modules -exe build/camera-check.exe
if ($LASTEXITCODE) { throw 'Camera fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-15/$(Get-Date -Format yyyyMMdd-HHmmss)"
$exe = (Resolve-Path build/camera.exe).Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
```

## Check a missing shader

Copy the executable, SDL3 and its shader directory into a disposable
package. Keep all manifests for the selected backend and omit only the
named shader.

```powershell
$shaderFolder = 'shaders'
$missingShader = 'rectangle.vert.spv'
$partial = Join-Path $run.FullName 'missing-package'
New-Item -ItemType Directory -Path "$partial\$shaderFolder" -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath 'build\camera-check.exe', 'build\SDL3.dll' -Destination $partial -ErrorAction Stop
Get-ChildItem -LiteralPath "build\$shaderFolder" -File |
    Where-Object Name -ne $missingShader |
    Copy-Item -Destination "$partial\$shaderFolder" -ErrorAction Stop
$partialExe = Join-Path $partial 'camera-check.exe'
$missingLog = Join-Path $run.FullName 'missing.log'
& $partialExe $run.FullName > $missingLog 2>&1
$diagnostic = Select-String -LiteralPath $missingLog -Pattern "could not load.*$([regex]::Escape($missingShader))"
if ($LASTEXITCODE -ne 1 -or !$diagnostic) { throw "Expected a missing $missingShader error. See $missingLog" }
$diagnostic
```

Expect the window to close and the message to name
`rectangle.vert.spv` in the executable's `shaders` folder and `tools/build-shaders.ps1`.

## Check markers and pointer coordinates

Leave the [fixture](../fixtures/camera.jai) window visible. It handles
the resize and closes on its own.

```powershell
.\build\camera-check.exe $run.FullName > "$run\camera-check.log" 2>&1
if ($LASTEXITCODE) { throw 'Check camera-check.log' }
Get-Content -LiteralPath "$run\camera-check.log"
```

Expect `ready SDL`, the display scale, the Vulkan device, four matching
images, and `PASS Vulkan camera`. Inspect the four BMPs in `$run`.
The fixture draws three squares, each 20 world units across, on RGB
(17, 24, 39). Blue (56, 189, 248) marks (-80, -40), orange (251, 146, 60)
marks (0, 0), and green (74, 222, 128) marks (100, 60).

| Image | Viewport | Camera target | Zoom | Blue center | Orange center | Green center |
| --- | --- | --- | --- | --- | --- | --- |
| `initial.bmp` | 400 × 240 | (0, 0) | 1 | (120, 80) | (200, 120) | (300, 180) |
| `panned.bmp` | 400 × 240 | (18, 4) | 1 | (102, 76) | (182, 116) | (282, 176) |
| `zoomed.bmp` | 400 × 240 | (18, 4) | 2 | (4, 32) | (164, 112) | (364, 232) |
| `resized.bmp` | 520 × 320 | (18, 4) | 2 | (64, 72) | (224, 152) | (424, 272) |

At zoom 2, expect 40 pixels per side. Before the resize, only columns
0 through 23 of the client contain blue. Green spans rows 212 through
239. After the resize all three squares fit. The [capture helper](../fixtures/capture/module.jai)
checks every pixel of the fixture's client area.

The camera offset is the middle of the viewport in every row. The
fixture sends motion events to its own window ID at the listed centers.
It reads `get_mouse_position()` and checks each `get_screen_to_world_2d`
result against the marker's world position. `get_world_to_screen_2d`
must restore the original mouse coordinates.

Check the same round trips at the viewport center and four corners.
Use the outer edges, including the full width and height. For the last
row, (0, 0) maps to (-112, -76), (520, 320) maps to (148, 84), and
(260, 160) maps to (18, 4).

Before opening the window, the fixture checks that both conversions
return (0, 0) for a NaN or infinite zoom, an infinite target and a NaN
point. A zoom of 0 must give (0, 0) for the world, and so must overflow
in each direction. A valid point outside the viewport must stay
outside. At zoom 0.5 with target (18, 4) and the offset (200.5, 120.5),
screen (-9, 250) maps to world (-401, 263) and back.

## Check drawing through the camera

The [camera drawing fixture](../fixtures/camera_drawing.jai) draws a rectangle, a
turned rectangle, a pixel, two textures, a letter, circles, outlines and lines
around the world point (10000, -5000). It uses the cameras below, all with the
offset (180, 140). A magenta rectangle at the world point (10, 20) must stay
invisible. The gold score line at the top is drawn after `end_mode_2d`.

| Image | Zoom | Rotation |
| --- | --- | --- |
| `camera-1.bmp` | 2 | 0 |
| `camera-2.bmp` | 2 | 36.87 degrees, a 3-4-5 turn clockwise |
| `camera-3.bmp` | 1 | 90 degrees |
| `camera-4.bmp` | -2 | 0, which looks like a half turn |

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/camera_drawing.jai -import_dir modules -exe build/camera-drawing.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Camera drawing build failed for $backend" }
    .\build\camera-drawing.exe $run.FullName
    if ($LASTEXITCODE) { throw "Camera drawing check failed for $backend" }
}
```

Expect four matches of 100,800 pixels and `PASS camera drawing` for each
renderer. The expected color of a pixel comes from turning its center back into
the world with `rotate(screen - offset, -rotation) / zoom + target`.

In every frame the fixture also draws into a render texture while the camera is
active. That texture must ignore the camera, and the camera must be active again
afterwards. A second camera, a camera with NaN, a 3D view inside the camera and
an extra `end_mode_2d` must fail without changing the picture. A frame that ends
with an open camera must fail, and the next frame must draw normally.

## Try the camera controls

Run the same example executable from the project root. Keep its
640 × 360 client area at the original size for the first three steps.
The line of text at the top must stay in its place in every step.

```powershell
& $exe > "$run\example.log" 2>&1
$LASTEXITCODE
```

1. Move the pointer off the markers. Expect three blue squares centered
   at (240, 140), (320, 180), and (420, 240). Move over each one.
   Only the square under the pointer turns orange.
2. Press Right, then Down. The centers move 20 units left and up to
   (220, 120), (300, 160), and (400, 220).
3. Press I once. Expect centers (120, 60), (280, 140), and (480, 260).
   Check the first square at (100, 40) for orange. At (140, 60) or
   (120, 80), expect blue. The right and bottom edges lie outside.
4. Resize the client area. The centers move by half the change in width
   and height. At 800 × 480, check for orange at (200, 120), (360, 200),
   and (560, 320) in turn.
5. Press O to halve the zoom. Repeat O and I to check the limits of
   0.5 and 4. Press R to center the origin and restore zoom 1.
6. Press Escape. Expect the window to close with exit code 0. Run the
   example again and use the title bar's **Close** button.

```powershell
& $exe > "$run\close.log" 2>&1
$LASTEXITCODE
$scenarioLogs = "$run\missing.log", "$run\camera-check.log", "$run\example.log", "$run\close.log"
Select-String -LiteralPath $scenarioLogs -Pattern 'Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD'
```

## Keep the evidence

Expect exit code 0 on both normal exits. Check all four logs for
active validation, synchronization, and object lifetime checks.
Investigate warnings, errors, or hazards. A timeout, missing layer,
or missing capture leaves verification incomplete. Stop only the
process you started if it hangs.

Keep the logs, fixture images, and lossless client captures of the
example before and after pan, zoom, and resize. Record the revision,
Windows build, device, driver, display scale, inputs, and exit codes
in `$run`. Close this PowerShell session to clear the layer overrides.
