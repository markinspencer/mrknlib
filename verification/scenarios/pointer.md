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

$run = New-Item -ItemType Directory -Path "verification/runs/T-013/$(Get-Date -Format yyyyMMdd-HHmmss)"
$exe = (Resolve-Path build/pointer.exe).Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
```

## Check missing shaders and retry

Start the example in the empty run folder. Leave the shaders in place.

```powershell
Push-Location $run
try {
    & $exe > missing.log 2>&1
    if ($LASTEXITCODE -ne 1) { throw 'Expected a missing shader error' }
} finally {
    Pop-Location
}
Select-String -LiteralPath "$run\missing.log" -Pattern 'Could not load'
```

Expect the window to close and the message to name
`build/shaders/rectangle.vert.spv` and `tools/build-shaders.ps1`.
Run the same executable from the project root. Keep the window open
for the next checks.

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
Select-String -Path "$run\*.log" -Pattern 'Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD'
```

Check all three logs for active validation, synchronization and object
lifetime checks. Investigate any warnings, validation errors or hazards.
If the example hangs, stop only that process. Close the PowerShell session
to clear the layer settings.

Keep the logs and captures of both colors, a drag, resize and restore
in `$run`. Record the revision, commands, exit codes, Windows build,
GPU, driver, input positions and observed pixels.
