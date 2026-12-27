# Verify Vulkan frame recovery on Windows

Use a connected Windows x64 desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Check the [renderer's Vulkan requirements](../../modules/mrknlib/README.md#draw-a-frame),
including swapchain maintenance support for presentation fences.
Run the commands from the project root in a fresh PowerShell session.
Leave both windows alone while the [frame fixture](../fixtures/frames.jai)
resizes, minimizes and restores them.
Use [frame ownership and recovery](frame-recovery.md) to check caller
cancellation and stale-owner behavior on both renderers.
Check delta, elapsed time, FPS, and pacing during these transitions.
[Frame timing scenario](timing.md) · [R2 Vulkan checklist](release-2.md)

## Record the frames and Vulkan calls

```powershell
jaic verification/fixtures/frames.jai -import_dir modules -exe build/frames.exe
if ($LASTEXITCODE) { throw 'Frame fixture build failed' }

$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'

$run = New-Item -ItemType Directory -Path "verification/runs/issue-9/$(Get-Date -Format yyyyMMdd-HHmmss)"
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
`get_render_width()` and `get_render_height()`, and compares them with the typed renderer extent after each
presentation. Before the first frame at the new size, query for the old
swapchain extent.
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

When Windows and the library report a minimized window and the render size is
still the last one, the fixture attempts three magenta clears. Each must return
`false, ""`.
The renderer query reports the previous active swapchain throughout.
Check that the API dump shows no acquisition, submission or presentation
in any of the four intervals. Confirm successful work on both sides.

```powershell
$trace = Get-Content -Raw -LiteralPath "$run\frames.log"
$interval = '(?ms)^BEGIN suspended\r?\n.*?^END suspended\r?$'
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
must disappear, `renderer_info().active` must be false and drawing after close must
return `false` with an error. Expect two `Closed session` lines in one
process, `PASS Vulkan frame cycles` and exit code zero.

Check each instance for `Current Validation Enabled`, `Synchronization`
and `Object lifetime`. Inspect the full log for validation errors, warnings
and synchronization hazards. Record any unavailable diagnostics. Missing
layer evidence, a missing image or a timeout leaves verification incomplete.

## Check an interrupted frame

After synchronization or teardown changes, check for work still pending
after [acquisition](https://docs.vulkan.org/spec/latest/chapters/VK_KHR_surface/wsi.html#vkAcquireNextImageKHR)
or [device loss](https://docs.vulkan.org/spec/latest/chapters/devsandqueues.html#devsandqueues-lost-device).
Keep the layer settings above. Use a fresh disposable copy of `modules/`
and `verification/fixtures/` per row. Never reset the driver.

| Real call | Substitute result | Fences to protect |
| --- | --- | ---: |
| `vkResetCommandBuffer` after acquisition | `.ERROR_OUT_OF_DEVICE_MEMORY` | 1 |
| `vkAcquireNextImageKHR` | `.ERROR_DEVICE_LOST` | 1 |
| `vkQueueSubmit` | `.ERROR_DEVICE_LOST` | 2 |
| `vkQueuePresentKHR` | `.ERROR_DEVICE_LOST` | 3 |

In the [Vulkan module](../../modules/mrknlib/vulkan/module.jai), declare
`probe_fired: bool;` and `safety_count: u32;` beside `renderer`. Insert this
block immediately after the selected call, before handling its result.
Replace the submission example's count and result with the row's values.

```jai
if !probe_fired && result == .SUCCESS {
    probe_fired = true;
    safety_count = 2;
    result = .ERROR_DEVICE_LOST;
}
```

Before running, protect the real work with an independent wait in
`shutdown` just before the first resource destruction.

```jai
if safety_count > 0 {
    actual: [3] VkFence = .[acquisition, finished, presented];
    print("Safety wait\n");
    result_guard := vkWaitForFences(device, safety_count, actual.data, VK_TRUE, 5000000000);
    if result_guard != .SUCCESS exit(1);
    safety_count = 0;
}
```

In the [clear fixture](../fixtures/clear.jai), insert this before the
first `present`. Keep both existing draws to check recovery in the same window.

```jai
ok, error = present_clear(.{r = 255, b = 255});
print("Probe %\n", error);
check(!ok && error.count > 0 && !mrknlib.window_should_close(), "recoverable draw failure");
mrknlib.poll_input_events();
```

Run in each copy's root.

```powershell
$env:VK_APIDUMP_DETAILED = 'true'
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
jaic verification/fixtures/clear.jai -import_dir modules -exe build/probe.exe
if ($LASTEXITCODE) { throw 'Diagnostic build failed' }
.\build\probe.exe > probe.log 2>&1
if ($LASTEXITCODE) { throw 'Check probe.log' }
```

In `probe.log`, find `fence` for acquisition and submission and `pFences`
for presentation. Before `Safety wait`, each accepted handle needs a
[successful wait](https://docs.vulkan.org/refpages/latest/refpages/source/vkWaitForFences.html)
with `waitAll` set to 1 or equivalent completion evidence. Fail if only
the diagnostic wait covers a handle. That wait must also succeed. If a
wait fails without proving completion, the renderer must retain the
window and resources until a safe retry.

Check the selected error on the `Probe` line, both [clear images](clear.md#check-the-pixels),
clean validation and exit code zero. Save each log and image pair before
discarding the copies.

## Keep evidence and clean up

If the fixture hangs, stop only that process. Keep the log, images, revision,
Windows build and driver version in the [local run folder](../README.md#add-a-product-scenario).
Close the PowerShell session to clear the layer overrides.
