# Compare Windows renderers

Use a connected Windows x64 desktop and a clean disposable checkout.
Follow the [compiler](../../README.md#build-the-standalone-consumer)
and [graphics setup](../../README.md#set-up-window-and-graphics-tools).
Start a fresh PowerShell session in the checkout. Keep the fixture
windows visible and let them close on their own.

For typed renderer metadata, also run the
[renderer information scenario](renderer-info.md).

## Check the selection and dependencies

Build the same [clear](../fixtures/clear.jai) and [frame](../fixtures/frames.jai)
callers for each backend. The compiler option selects the backend. The
argument to each fixture supplies the expected name independently.

```powershell
$run = New-Item -ItemType Directory -Path "verification/runs/issue-38/$(Get-Date -Format yyyyMMdd-HHmmss)"
$bin = (New-Item -ItemType Directory -Path build -Force).FullName
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:MRKN_D3D12_DEBUG = '1'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'

foreach ($backend in 'vulkan', 'd3d12') {
    $folder = New-Item -ItemType Directory -Path "$run\$backend"
    foreach ($name in 'clear', 'frames') {
        $exe = "$bin\$name-$backend.exe"
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe $exe - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "Build failed for $exe" }
        dumpbin /dependents $exe > "$folder\$name-imports.log"
        if ($LASTEXITCODE) { throw "Cannot inspect $exe" }
    }
}
jaic verification/fixtures/clear.jai -import_dir modules -exe "$run\invalid.exe" - mrkn_backend=invalid
if (!$LASTEXITCODE -or (Test-Path "$run\invalid.exe")) { throw 'Accepted an unknown backend' }
```

Expect a diagnostic listing `mrkn_backend=vulkan` and `mrkn_backend=d3d12`.
Repeat with both options after the same `-` and expect rejection.
Inspect the import logs. The Vulkan programs need `vulkan-1.dll`.
The Direct3D 12 programs need `d3d12.dll` and `dxgi.dll`. Reject a
dependency on the other graphics API.

## Check startup and pixels

Point [SDL's Vulkan loader](https://wiki.libsdl.org/SDL3/SDL_HINT_VULKAN_LIBRARY)
at a missing file in this session. Require an explicit Vulkan window error.
Keep the missing path for both Direct3D 12 programs, then remove it for Vulkan.

```powershell
$env:SDL_VULKAN_LIBRARY = "$run\missing-vulkan.dll"
Push-Location $run
try {
    & "$bin\clear-vulkan.exe" vulkan > missing.log 2>&1
    if ($LASTEXITCODE -ne 1) { throw 'Expected a Vulkan startup failure' }
    foreach ($backend in 'd3d12', 'vulkan') {
        if ($backend -eq 'vulkan') { $env:SDL_VULKAN_LIBRARY = $null }
        Push-Location $backend
        try {
            foreach ($name in 'clear', 'frames') {
                & "$bin\$name-$backend.exe" $backend > "$name.log" 2>&1
                if ($LASTEXITCODE) { throw "Check $backend\$name.log" }
            }
        } finally {
            Pop-Location
        }
    }
} finally {
    Pop-Location
    $env:SDL_VULKAN_LIBRARY = $null
}
```

Check `missing.log` for a Vulkan window failure naming the missing file.
Inspect both sets of 12 BMPs against the [clear colors](clear.md#check-the-pixels)
and [frame table](frames.md#check-the-visible-frames). Every client pixel
must match the expected RGB exactly. Check that the second clear follows
temporary storage reuse. Each session must resize twice, skip three
clears per suspension, restore at the right dimensions, and close
immediately after presenting. Expect two closed sessions and a `PASS`
line naming the expected renderer in each successful log.

Run each clear program once with the opposite name. Expect exit code 1
and a diagnostic naming the expected and actual renderers.

Check the adapter, UNORM format, and extent in each log. The
[runtime check](../fixtures/renderer_check.jai) requires the selected
DLL to be loaded. A driver or overlay can load other DLLs. On Windows
build 26200 with a GeForce RTX 2060, `d3d12.dll` first appeared during
`vkCreateSwapchainKHR`, even at Vulkan-only revision `4465797`.

To investigate an extra DLL, repeat the run with and without validation.
In a disposable copy, omit the unselected renderer directory and rebuild.
Compare the import lists and captures with the original build.
To locate the first load, print
`Win.GetModuleHandleA("d3d12.dll") != null` before and after the Vulkan
swapchain call, with `Win :: #import "Windows";` in file scope.
Leave the system libraries in place.

## Check Direct3D 12 failure

Use a second disposable copy. In the [device module](../../modules/mrknlib/d3d12/module.jai)
replace `D3D_FEATURE_LEVEL._11_0` in the [device creation](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-d3d12createdevice)
call with `probe_level()`. Add this file-private procedure and state
to request an invalid feature level only on the first attempt.

```jai
attempt: int;

probe_level :: () -> D3D_FEATURE_LEVEL {
    attempt += 1;
    if attempt == 1 return cast(D3D_FEATURE_LEVEL) 0xffff;
    return ._11_0;
}
```

Insert this before the first `present` in the clear fixture. Keep the
existing successful draws to test recovery in the same window.

```jai
ok, error = mrknlib.present_clear(.{red = 255, blue = 255});
print("Probe %\n", error);
check(!ok && contains(error, "Direct3D 12") && contains(error, "D3D12CreateDevice") &&
      contains(error, "HRESULT"), "expected a Direct3D 12 device failure");
check(!mrknlib.renderer_info().active && !mrknlib.window_should_close(), "failed startup state");
mrknlib.poll_events();
```

Run from the second copy's root with the previous diagnostic settings.

```powershell
jaic verification/fixtures/clear.jai -import_dir modules -exe build/probe.exe - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Probe build failed' }
$probe = (Resolve-Path build/probe.exe).Path
Push-Location (New-Item -ItemType Directory -Path "$run\probe")
try {
    & $probe d3d12 > recovery.log 2>&1
    if ($LASTEXITCODE) { throw 'Check recovery.log' }
} finally {
    Pop-Location
}
```

Look for a Direct3D 12 device error with the HRESULT, then the same
Direct3D 12 adapter and both clear colors. Fail on a Vulkan fallback.
Repeat the normal Vulkan run after the probe.

## Inspect diagnostics

Check for `Direct3D 12 debug layer enabled`. If the runtime reports
`DXGI_ERROR_SDK_COMPONENT_MISSING`, record the unavailable diagnostics.
For [R2b](../../brain/Plans/Release-2b.md#acceptance-by-task), missing diagnostics block
the #98 probe and the required functional checks in #99, #93, #57, #58 and #100.
Confirm the active layer on the intended adapter and check Vulkan validation.
Disable both layers and tracing for timing runs.
The [debug layer](https://github.com/microsoft/DirectX-Specs/blob/master/d3d/D3D12Redistributable.md#d3d12-debug-layer)
requires Windows Graphics Tools, including with an application-local
Agility SDK. Check that completed and submitted fence values match
at shutdown. Expect two shutdown records in the frame log and zero
remaining device references. Investigate warnings, errors and live
resources. Run the [Vulkan clear](clear.md) and [frame checks](frames.md)
for synchronization, object lifetime, and interrupted frames.

Keep the revision, commands, exit codes, Windows build, GPU, driver,
tool versions, logs and captures in the [local run folder](../README.md#add-a-product-scenario).
Stop only a hung fixture. A timeout or missing frame leaves the check
incomplete. Close the session to clear the overrides.
