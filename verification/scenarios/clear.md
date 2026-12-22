# Verify visible Vulkan clears on Windows

Use a connected desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run these commands in a fresh PowerShell session from the project root.

## Build and run

```powershell
jaic verification/fixtures/clear.jai -import_dir modules -exe build/clear.exe
if ($LASTEXITCODE) { throw 'Clear fixture build failed' }
jaic verification/fixtures/clear_failure.jai -import_dir modules -exe build/clear_failure.exe
if ($LASTEXITCODE) { throw 'Recovery fixture build failed' }

$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'

$run = New-Item -ItemType Directory -Path "verification/runs/issue-7/$(Get-Date -Format yyyyMMdd-HHmmss)"
$bin = (Resolve-Path build).Path
Push-Location $run
try {
    & "$bin\clear.exe" > clear.log 2>&1
    if ($LASTEXITCODE) { throw 'Check clear.log' }
    & "$bin\clear_failure.exe" > recovery.log 2>&1
    if ($LASTEXITCODE) { throw 'Check recovery.log' }
} finally {
    Pop-Location
}
Select-String -Path "$run\*.log" -Pattern 'Validation|Synchronization|Object lifetime|vk(Create|Destroy)Instance|Vulkan|pixels RGB|Reused|PASS Vulkan|FAIL|VUID|SYNC-HAZARD'
```

Keep both windows visible and at their original size until they close.
Each fixture runs in a separate process. If one hangs, stop only that
fixture. Close the PowerShell session when finished to remove layer overrides.

## Check the pixels

The [clear fixture](../fixtures/clear.jai) presents two frames in the same
window with `push_allocator(temp)` active during both draws. Between them
it resets temporary storage and overwrites the first page. Check for
`Reused` and a positive byte count in the log. The second frame and clean
shutdown check that renderer resources survive reuse of caller storage.

The [capture helper](../fixtures/capture/module.jai) checks that the
visible window belongs to the fixture's process and thread. It uses
`PrintWindow` on the client area and waits up to five seconds for every
pixel to match. Inspect both BMPs in `$run` and check the log. Expect a
Vulkan device name, a UNORM format, the pixel size, `PASS Vulkan clears`
and exit code zero.

| File | Red | Green | Blue |
| --- | ---: | ---: | ---: |
| `blue.bmp` | 17 | 83 | 211 |
| `orange.bmp` | 229 | 121 | 34 |

## Check recovery and diagnostics

The [recovery fixture](../fixtures/clear_failure.jai) passes a null
window to the private renderer. SDL must reject the surface request
after Vulkan instance creation. Look for `SDL Vulkan surface creation
failed (Invalid window)`. The fixture then presents through the public
API in the valid window in the same process. Expect
`PASS Vulkan surface recovery` and exit code zero.

In `recovery.log`, check that the API dump shows the failed attempt's
instance destroyed before retry. Check that each successful instance
creation has a matching destruction in both logs. Look for
`Current Validation Enabled`, `Synchronization` and `Object lifetime`
in both logs. Check the complete logs for validation errors and
synchronization hazards. Missing layer evidence, missing images, or a
timeout leaves verification incomplete.

Keep the logs, both images, the revision, Windows build and driver version
in the [local run folder](../README.md#add-a-product-scenario).
