# Verify Vulkan frame recovery on Windows

Use a connected Windows x64 desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Check the [renderer's Vulkan requirements](../../modules/mrknlib/README.md#clearing-and-presenting-a-frame),
including swapchain maintenance support for presentation fences.
Run the commands from the project root in a fresh PowerShell session.
Leave both windows alone while the [frame fixture](../fixtures/frames.jai)
resizes, minimizes and restores them.

## Record the frames and Vulkan calls

```powershell
jaic verification/fixtures/frames.jai -import_dir modules -exe build/frames.exe
if ($LASTEXITCODE) { throw 'Frame fixture build failed' }

$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'

$run = New-Item -ItemType Directory -Path "verification/runs/T-010/$(Get-Date -Format yyyyMMdd-HHmmss)"
$bin = (Resolve-Path build).Path
Push-Location $run
try {
    & "$bin\frames.exe" > frames.log 2>&1
    if ($LASTEXITCODE) { throw 'Check frames.log' }
} finally {
    Pop-Location
}
Select-String -Path "$run\frames.log" -Pattern 'Validation|Synchronization|Object lifetime|^Vulkan|pixels RGB|suspended|Closed session|^PASS|^FAIL|VUID|SYNC-HAZARD'
```

## Check the visible frames

Look for a Vulkan device name and the first blue window at 400 by 240.
For each size, the fixture compares the Windows client area with
`drawable_size()` and checks the extent in `renderer_info()` on each frame.
The eighth frame changes the red channel. The
[capture helper](../fixtures/capture/module.jai) checks every visible client
pixel against that frame's RGB. Inspect the ten BMPs in `$run`.
The numbered files use session 1 or 2.

| File | Pixels | RGB |
| --- | --- | --- |
| `open.bmp` | 400x240 | 17, 83, 211 |
| `reopen.bmp` | 400x240 | 20, 177, 213 |
| `grow-*.bmp` | 520x320 | 229, 121, 34 |
| `restore-large-*.bmp` | 520x320 | 40, 179, 102 |
| `shrink-*.bmp` | 360x200 | 173, 41, 103 |
| `restore-small-*.bmp` | 360x200 | 75, 52, 198 |

## Check suspension

When Windows reports a minimized window and the drawable is 0x0, the
fixture attempts three magenta clears. Each must return `false, ""`.
Check that the API dump shows no acquisition, submission or presentation
in any of the four intervals. Confirm successful work on both sides.

```powershell
$trace = Get-Content -Raw -LiteralPath "$run\frames.log"
$interval = '(?ms)^BEGIN suspended 0x0\r?\n.*?^END suspended\r?$'
$pauses = [regex]::Matches($trace, $interval)
if ($pauses.Count -ne 4) { throw 'Missing suspension evidence' }
foreach ($pause in $pauses) {
    if ($pause.Value -match 'vk(AcquireNextImage|QueueSubmit|QueuePresent)') {
        throw 'Vulkan work during suspension'
    }
}
foreach ($active in [regex]::Split($trace, $interval)) {
    if ($active -notmatch 'vkAcquireNextImage.*VK_(SUCCESS|SUBOPTIMAL_KHR)' -or
        $active -notmatch 'vkQueueSubmit.*VK_SUCCESS' -or
        $active -notmatch 'vkQueuePresent.*VK_(SUCCESS|SUBOPTIMAL_KHR)') {
        throw 'Missing visible frame evidence'
    }
}
```

## Check shutdown and restart

After each small restore, find another successful submission and presentation
in `frames.log`. The fixture calls `close_window()` immediately after this
clear, without a caller wait or capture. Check that the renderer's shutdown
waits succeed and each Vulkan instance is destroyed. The native window
must disappear, `renderer_info()` must clear and drawing after close must
return `false` with an error. Expect two `Closed session` lines in one
process, `PASS Vulkan frame cycles` and exit code zero.

Check each instance for `Current Validation Enabled`, `Synchronization`
and `Object lifetime`. Inspect the full log for validation errors, warnings
and synchronization hazards. Record any unavailable diagnostics. Missing
layer evidence, a missing image or a timeout leaves verification incomplete.

If the fixture hangs, stop only that process. Keep the log, images, revision,
Windows build and driver version in the [local run folder](../README.md#add-a-product-scenario).
Close the PowerShell session to clear the layer overrides.
