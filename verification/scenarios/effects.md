# Verify scoped effects on Windows

Use a disposable Windows x64 checkout and a desktop with one drawable
pixel per logical unit. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and the [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run the commands from the repository root in one fresh PowerShell session.
The first sections cover Vulkan. Then [repeat on Direct3D 12](#repeat-on-direct3d-12).

## Capture the tint

Keep the [fixture](../fixtures/effects.jai) visible at 360 by 144.
It closes and reopens its own window to check that an unfinished effect
does not survive a restart. It also rejects an unmatched end, a start
outside a frame, nested effects and nonfinite parameters. Ending a frame
with an open effect must discard its rectangle and sprite before either
draw reaches the GPU. The next frame must start normally.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/effects.jai -import_dir modules -exe build/effects.exe
if ($LASTEXITCODE) { throw 'Example build failed' }
jaic verification/fixtures/effects.jai -import_dir modules -exe build/effect-check.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-21/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'

function Test-EffectFrames([string]$name, [string]$mode, [string]$exe = '.\build\effect-check.exe') {
    $folder = New-Item -ItemType Directory -Path (Join-Path $run.FullName $name)
    $log = Join-Path $folder.FullName 'scene.log'
    $options = @()
    if ($mode) { $options += $mode }
    & $exe $folder.FullName @options > $log 2>&1
    if ($LASTEXITCODE) { throw "Check $log" }
    Select-String -LiteralPath $log -Pattern ' draws |pixels matched|^Vulkan |^PASS|Rejected frame|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
    $draws = 0
    $counts = foreach ($line in Get-Content -LiteralPath $log) {
        if ($line -match '^vkCmdDraw\w*\(') { $draws++ }
        if ($line -match '^vkQueuePresentKHR\(') {
            if ($line -notmatch 'VK_SUCCESS') { throw $line }
            $draws
            $draws = 0
        }
    }
    $expected = if ($mode -eq 'missing') { '2' } else { '3,3,8,6,2' }
    if ($draws -or ($counts -join ',') -ne $expected) { throw "Unexpected draws $counts" }
    if ($mode -ne 'missing') {
        $reference = Get-FileHash -ErrorAction Stop -LiteralPath "$folder\layers-ref.bmp"
        $batched = Get-FileHash -ErrorAction Stop -LiteralPath "$folder\layers.bmp"
        if ($reference.Hash -ne $batched.Hash) { throw "Image mismatch in $name" }
    }
}
Test-EffectFrames tint
```

Expect `PASS Vulkan effects`, a Vulkan device name and a UNORM format.
The [capture helper](../fixtures/capture/module.jai) compares every RGB
channel of all 51,840 pixels with zero tolerance. Inspect the BMPs under
`$run\tint`. Count rows and columns from zero at the top left.

## Check the three draws

In `warm.bmp` and `cool.bmp`, columns 0 through 119 and 240 through 359
stay peach (240, 168, 96). Only the middle rectangle changes. Its scope
must retain the original parameter values after the caller overwrites
the array and tries to start a nested effect.

| Image | Parameters | Middle RGB with tint | Middle RGB with red and blue swapped |
| --- | --- | --- | --- |
| warm.bmp | 1, 0.5, 0.25, 1 | 240, 84, 24 | 96, 84, 60 |
| cool.bmp | 0.25, 1, 1, 1 | 60, 168, 96 | 24, 168, 240 |

## Check order and parameter changes within one frame

Compare `layers-ref.bmp` at batch limit 1 with `layers.bmp` at the
default limit. Both frames draw two rectangles, a disk, four sprites
and a line in that order. The cool rectangle and disk share a batch.
The first two sprites use the same texture and the same parameters
in separate scopes, so they share a batch too. The third sprite changes
opacity. The last sprite and line use ordinary drawing.

| Pixel | Visible layer | Tint RGB | Swapped RGB |
| --- | --- | --- | --- |
| 10, 10 | Warm rectangle | 240, 84, 24 | 96, 84, 60 |
| 60, 72 | Cool disk | 60, 168, 96 | 24, 168, 240 |
| 160, 10 | Cool rectangle | 60, 168, 96 | 24, 168, 240 |
| 160, 40 and 210, 40 | Cool sprites | 18, 144, 96 | 24, 144, 72 |
| 260, 40 | Translucent sprite | 64, 160, 96 | 48, 160, 184 |
| 320, 40 | Ordinary sprite | 72, 144, 96 | 72, 144, 96 |
| 260, 72 | Ordinary line | 17, 24, 39 | 17, 24, 39 |

The sprite selects the second texel (216, 144, 96) and tints red by
85/255. That gives (72, 144, 96) before the effect. For the translucent
sprite, add one third of the effect RGB to two thirds of the cool
rectangle RGB. The final frame, `plain.bmp`, shows the ordinary sprite
centered on a peach background. No effect carries over.

Compare the `frame_stats()` output with the native draw counts. In order,
expect 3, 3, 8, 6 and 2 draws. Only `draw_rectangle` calls count toward
`rectangle_calls`, so expect 3, 3, 2, 2 and 1.

Run the [package scenario](package.md) to exercise a custom effect after moving
its executable and shader folder.

## Remove each effect shader

Start each check from a fresh package with SDL3 and all manifests for the
selected backend.
Leave out only the effect shader named by that check.

```powershell
foreach ($kind in 'rectangle', 'sprite') {
    $file = "$kind.effect.frag.spv"
    $partial = Join-Path $run.FullName "missing-$kind-package"
    New-Item -ItemType Directory -Path "$partial\shaders" -ErrorAction Stop | Out-Null
    Copy-Item -LiteralPath 'build\effect-check.exe', 'build\SDL3.dll' -Destination $partial -ErrorAction Stop
    Get-ChildItem -LiteralPath build\shaders -File |
        Where-Object Name -ne $file |
        Copy-Item -Destination "$partial\shaders" -ErrorAction Stop
    Test-EffectFrames "missing-$kind" missing "$partial\effect-check.exe"
}
```

Check that `Rejected frame` names the missing file and `build-shaders.ps1`.
Expect zero native draws for that frame. The next frame uses the same
window and texture. Expect two draws and the same `plain.bmp` as before.
For a rejected resource binding, run the [shader checks](shaders.md).

## Replace the tint with custom HLSL

Build an effect that swaps red and blue before multiplying. Run the
same Jai executable with the swapped RGB expectations above.

```powershell
$custom = Join-Path $run.FullName 'channel swap.hlsl'
@'
float4 effect(float4 color, float4 parameters) {
    return color.bgra * parameters;
}
'@ | Set-Content -LiteralPath $custom -Encoding ASCII
$customPackage = Join-Path $run.FullName 'custom-package'
New-Item -ItemType Directory -Path $customPackage -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath 'build\effect-check.exe', 'build\SDL3.dll' -Destination $customPackage -ErrorAction Stop
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Effect $custom -OutputDirectory $customPackage
if ($LASTEXITCODE) { throw 'Custom shader build failed' }
Test-EffectFrames custom swizzle "$customPackage\effect-check.exe"
```

Inspect the images under `$run\custom`. To confirm the fixture can
distinguish this shader from the tint, run the custom package with the original
RGB expectations. Then verify the original package again.

```powershell
$control = New-Item -ItemType Directory -Path (Join-Path $run.FullName 'control')
& "$customPackage\effect-check.exe" $control.FullName > "$control\scene.log" 2>&1
if ($LASTEXITCODE -ne 1) { throw 'Expected the incorrect tint check to fail' }
Select-String -LiteralPath "$control\scene.log" -Pattern 'FAIL'
Test-EffectFrames restored
```

Expect the control to report (96, 84, 60) at (120, 0) in place of
(240, 84, 24). All five restored captures must match the tint again.

## Run the example

Turn off the API dump before starting the [interactive example](../../examples/effects.jai).

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
.\build\effects.exe > "$run\example.log" 2>&1
if ($LASTEXITCODE) { throw 'Check example.log' }
```

At 480 by 200, check the disk centers at (88, 100), (240, 100) and
(392, 100). Expect the warm colors above. Press **Space** to change
only the middle disk to the cool color. Enlarge the window, minimize,
restore and press **Space** again. Expect the original warm colors.
Press **Escape** to exit.

Check the logs for active synchronization and object lifetime validation.
Investigate any warning, error or hazard. A timeout, missing capture or
inactive layer leaves the check open. Stop only a hung fixture you started.
Keep the logs, captures, revision, driver version and Windows build with the
run. Close the session to clear the environment overrides.

## Repeat on Direct3D 12

Use a fresh PowerShell session at the repository root. Repeat the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Put a
[DXIL compiler](../../shaders/README.md) and Python 3.12 or newer on `PATH`.

The pixels and draw counts above also apply here. Expect
`PASS Direct3D 12 effects` and file names that end in `.dxil`. Direct3D 12 has
no API dump. The commands build the fixture a second time with a copy of the
modules that prints each native draw, and count the draws in that log.

```powershell
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:MRKN_D3D12_DEBUG = '1'
$run = New-Item -ItemType Directory -Path "verification/runs/effects-d3d12-$(Get-Date -Format yyyyMMdd-HHmmss)"
$package = Join-Path $run.FullName 'package'
$traced = Join-Path $run.FullName 'traced-modules'
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12 -OutputDirectory $package
if ($LASTEXITCODE) { throw 'Shader build failed' }
python -B verification/fixtures/lighting_trace.py stage trace $traced
if ($LASTEXITCODE) { throw 'Trace staging failed' }
jaic examples/effects.jai -import_dir modules -exe "$package\effects.exe" - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Example build failed' }
jaic verification/fixtures/effects.jai -import_dir modules -exe "$package\effect-check.exe" - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Fixture build failed' }
jaic verification/fixtures/effects.jai -import_dir $traced -exe "$package\effect-traced.exe" - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Traced fixture build failed' }

function Test-EffectFrames([string]$name, [string]$mode, [string]$folder = $package) {
    $options = @()
    if ($mode) { $options += $mode }
    foreach ($build in 'check', 'traced') {
        $output = New-Item -ItemType Directory -Path (Join-Path $run.FullName "$name-$build")
        $log = Join-Path $output.FullName 'scene.log'
        & "$folder\effect-$build.exe" $output.FullName @options > $log 2>&1
        if ($LASTEXITCODE) { throw "Check $log" }
        if (!(Select-String -LiteralPath $log -Pattern '^PASS Direct3D 12 effects$')) { throw "No PASS line in $log" }
        if (!(Select-String -LiteralPath $log -Pattern '^Direct3D 12 debug layer enabled\.$')) { throw "Inactive debug layer in $log" }
        if (Select-String -LiteralPath $log -Pattern '^Direct3D 12 (CORRUPTION|ERROR|WARNING|INFO|MESSAGE) ') { throw "Direct3D 12 message in $log" }
        $stops = @(Select-String -LiteralPath $log -Pattern '^Direct3D 12 shutdown fence (\d+)/(\d+), device references (\d+)$')
        if (!$stops) { throw "No shutdown record in $log" }
        foreach ($stop in $stops) {
            $values = $stop.Matches[0].Groups
            if ($values[1].Value -ne $values[2].Value -or $values[3].Value -ne '0') { throw $stop.Line }
        }
    }
    $draws = 0
    $counts = foreach ($line in Get-Content -LiteralPath $log) {
        if ($line -match '^TRACE (vertices|indexed) ') { $draws++ }
        if ($line -match '^TRACE present ') {
            if ($line -ne 'TRACE present 0') { throw $line }
            $draws
            $draws = 0
        }
    }
    $expected = if ($mode -eq 'missing') { '2' } else { '3,3,8,6,2' }
    if ($draws -or ($counts -join ',') -ne $expected) { throw "Unexpected draws $counts" }
    $first = Join-Path $run.FullName "$name-check"
    $images = if ($mode -eq 'missing') { 'plain.bmp' } else { 'warm.bmp', 'cool.bmp', 'layers-ref.bmp', 'layers.bmp', 'plain.bmp' }
    foreach ($image in $images) {
        $copy = Join-Path $run.FullName "$name-traced\$image"
        if ((Get-FileHash -ErrorAction Stop -LiteralPath "$first\$image").Hash -ne
            (Get-FileHash -ErrorAction Stop -LiteralPath $copy).Hash) { throw "Traced image differs in $name" }
    }
    if ($mode -ne 'missing') {
        $reference = Get-FileHash -ErrorAction Stop -LiteralPath "$first\layers-ref.bmp"
        $batched = Get-FileHash -ErrorAction Stop -LiteralPath "$first\layers.bmp"
        if ($reference.Hash -ne $batched.Hash) { throw "Image mismatch in $name" }
    }
}
Test-EffectFrames tint

function Copy-EffectPackage([string]$name, [string]$omitted) {
    $partial = New-Item -ItemType Directory -Path (Join-Path $run.FullName $name)
    New-Item -ItemType Directory -Path "$partial\dxil" | Out-Null
    Copy-Item -Path "$package\*.exe", "$package\SDL3.dll" -Destination $partial -ErrorAction Stop
    Get-ChildItem -LiteralPath "$package\dxil" -File |
        Where-Object Name -ne $omitted |
        Copy-Item -Destination "$partial\dxil" -ErrorAction Stop
    $partial.FullName
}

foreach ($kind in 'rectangle', 'sprite') {
    $file = "$kind.effect.frag.dxil"
    Test-EffectFrames "missing-$kind" missing (Copy-EffectPackage "missing-$kind-package" $file)
    foreach ($build in 'check', 'traced') {
        $log = Join-Path $run.FullName "missing-$kind-$build\scene.log"
        $rejected = "^Rejected frame: .*$([regex]::Escape($file)).*build-shaders\.ps1"
        if (!(Select-String -LiteralPath $log -Pattern $rejected)) { throw "Check the rejected frame in $log" }
    }
}

$custom = Join-Path $run.FullName 'channel swap.hlsl'
@'
float4 effect(float4 color, float4 parameters) {
    return color.bgra * parameters;
}
'@ | Set-Content -LiteralPath $custom -Encoding ASCII
$customPackage = (New-Item -ItemType Directory -Path (Join-Path $run.FullName 'custom-package')).FullName
Copy-Item -Path "$package\*.exe", "$package\SDL3.dll" -Destination $customPackage -ErrorAction Stop
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12 -Effect $custom -OutputDirectory $customPackage
if ($LASTEXITCODE) { throw 'Custom shader build failed' }
Test-EffectFrames custom swizzle $customPackage

$control = New-Item -ItemType Directory -Path (Join-Path $run.FullName 'control')
& "$customPackage\effect-check.exe" $control.FullName > "$control\scene.log" 2>&1
if ($LASTEXITCODE -ne 1) { throw 'Expected the incorrect tint check to fail' }
if (!(Select-String -LiteralPath "$control\scene.log" -Pattern '96, 84, 60')) { throw 'The control failed for another reason' }
Test-EffectFrames restored

& "$package\effects.exe" > "$run\example.log" 2>&1
if ($LASTEXITCODE) { throw 'Check example.log' }
```

The last command opens the interactive example. Repeat the actions from
[Run the example](#run-the-example). In `example.log`, expect
`Direct3D 12 debug layer enabled.` and no Direct3D 12 warning or error.
The shutdown line must show two equal fence values and `device references 0`.
