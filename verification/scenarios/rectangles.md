# Verify Vulkan rectangles on Windows

Use a connected Windows x64 desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run these commands from the project root in a fresh PowerShell session.
Keep the fixture window visible at its original size until it closes.

## Build the consumer and shaders

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/rectangles.jai -import_dir modules -exe build/rectangles.exe
if ($LASTEXITCODE) { throw 'Rectangle fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-10/$(Get-Date -Format yyyyMMdd-HHmmss)"
$exe = (Resolve-Path build/rectangles.exe).Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
```

## Check a missing shader and retry

Copy the executable, SDL3 and its shader directory into a disposable
package. Keep all manifests for the selected backend and omit only the
named shader. Retry with the original executable and complete shaders.

```powershell
$shaderFolder = 'shaders'
$missingShader = 'rectangle.frag.spv'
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
& $exe $run.FullName > "$run\rectangles.log" 2>&1
if ($LASTEXITCODE) { throw 'Check rectangles.log' }
$scenarioLogs = "$run\missing.log", "$run\rectangles.log"
Select-String -LiteralPath $scenarioLogs -Pattern '^FAIL|^PASS|^Vulkan|pixels|Validation|Synchronization|Object lifetime|VUID|SYNC-HAZARD|vkDestroyInstance'
```

In `missing.log`, find the `end_frame` diagnostic naming
`rectangle.frag.spv` in the executable's `shaders` folder. Check that the window closes and
Vulkan destroys the instance. In `rectangles.log`, expect a Vulkan device
name, a UNORM format, `400x240`, three matching images, and
`PASS Vulkan rectangles`.

## Check every pixel

Inspect all three 400 by 240 BMPs in `$run`. The [fixture](../fixtures/rectangles.jai)
uses 400 by 240 logical units. The [capture helper](../fixtures/capture/module.jai)
reads only this process's client area. It waits up to five seconds for every
pixel to match. The ranges below include both endpoints. Count from zero
at the top left.

- In `off-center.bmp`, expect RGB (232, 64, 31) at x 37 through 137 and
  y 29 through 81. All other pixels must be (17, 83, 211). A nested
  `begin_frame` and a `present_clear` during this frame must each return
  an error and leave the drawing intact.
- In `overlap.bmp`, check the regions below. The last draw wins where
  opaque rectangles overlap. The translucent draw uses [source-over blending](../../shaders/README.md#color-and-bindings)
  with alpha 85. One third of (243, 36, 201) plus two thirds of
  (21, 180, 102) gives (95, 132, 135) exactly. Expect (41, 28, 73)
  everywhere else. The magenta rectangles have zero or negative dimensions
  or lie outside the window. Check that no magenta pixels appear.
- In `empty.bmp`, expect (66, 38, 108) everywhere. Any leftover geometry
  from the previous frame fails this check.

| Region in draw order | Visible x | Visible y | RGB |
| --- | --- | --- | --- |
| Clipped top left | 0 to 57 | 0 to 39 | 245, 190, 41 |
| Clipped bottom right | 377 to 399 | 203 to 239 | 39, 161, 242 |
| First opaque rectangle | 144 to 266 | 76 to 157 | 232, 64, 31 |
| Second opaque rectangle | 217 to 342 | 118 to 179 | 21, 180, 102 |
| Translucent overlay | 225 to 272 | 136 to 164 | 95, 132, 135 |

## Check that native details stay private

Use Jacket 0.47.0 on `PATH`. The `-check` option stops after the compiler
checks the import, so the standalone consumer setup is enough. Enter the full
path to `modules` in the checkout or extracted copy.
From the project root, use the path printed by `(Resolve-Path .\modules).Path`.
Each file uses one member so a failure in one lookup cannot hide another.

```powershell
$probeModules = (Resolve-Path -LiteralPath (Read-Host 'Full path to the modules folder') -ErrorAction Stop).Path
$probeRun = Join-Path ([System.IO.Path]::GetTempPath()) "mrknlib-privacy-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $probeRun -ErrorAction Stop | Out-Null
$members = @(
    'renderer_info()', 'window.handle', 'backend.description()', 'frame.active', 'input.x',
    'platform.window.handle', 'graphics.backend.description()'
)
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($member in $members) {
        $name = $member.Split('(')[0].Split('.')[0]
        $source = 'mrknlib :: #import "mrknlib"; #import "Basic"; main :: () { print("%\n", mrknlib.' + $member + '); }'
        Set-Content -LiteralPath "$probeRun\$name.jai" -Value $source -Encoding ASCII -ErrorAction Stop
        jaic "$probeRun\$name.jai" -import_dir "$probeModules" -check - "mrkn_backend=$backend" > "$probeRun\$name-$backend.log" 2>&1
        "$backend $member exited $LASTEXITCODE"
        Get-Content -LiteralPath "$probeRun\$name-$backend.log"
    }
}
"Privacy check logs are in $probeRun"
```

Expect exit code 0 for `mrknlib.renderer_info()` on both selections.
Each private lookup must exit 1 with `unknown-module-member` naming
the first member after `mrknlib`. An unrelated compile failure leaves the
check incomplete.

## Check quarter turns and negative sides

The [quarter turn fixture](../fixtures/quarter_turns.jai) turns rectangles, a
texture and a letter by 0, 90, 180, 270, -90, -180, -270, 360, 450 and 540
degrees. Positive angles turn clockwise.

```powershell
$output = New-Item -ItemType Directory -Force build/quarter-turns
foreach ($backend in 'd3d12', 'vulkan') {
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/quarter_turns.jai -import_dir modules -exe build/quarter-turns.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Quarter turn build failed for $backend" }
    .\build\quarter-turns.exe $output.FullName
    if ($LASTEXITCODE) { throw "Quarter turn check failed for $backend" }
}
```

Expect two matches of 112,000 pixels and `PASS quarter turns` for each
renderer. `cells.bmp` has a column for each angle and these rows.

1. A 24 by 12 rectangle around its center. A half turn covers the same pixels
   as no turn.
2. The same rectangle given by its lower right corner with both sides negative.
   It covers the same pixels as row 1.
3. Rectangles with one negative side. They draw nothing, as in raylib.
4. A texture with red, green, blue and gold corners. The corners turn with it.
5. The same texture mirrored from left to right, then turned.
6. The same texture mirrored from top to bottom, then turned.
7. The letter F.

`large.bmp` shows part of an F turned by 180 degrees at 257 times its base
size.

## Keep the evidence

In both Vulkan logs, check for `Current Validation Enabled`,
`Synchronization` and `Object lifetime`. Inspect both logs for warnings,
errors and synchronization hazards. Missing layer evidence, a timeout
or a missing image leaves verification incomplete. If the fixture hangs,
stop only that process. Keep the logs, images, revision, Windows build
and driver version in the [run folder](../README.md#add-a-product-scenario).
Close the PowerShell session to clear the layer overrides.
