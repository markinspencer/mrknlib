# Measure a reusable indexed mesh on Windows

Run the [quad and split checks](benchmark.md) and both grids on one Windows x64
desktop at 100% scale. Record the host, load, display, driver, power plan and
compiler as in the [quad benchmark](benchmark.md#build-the-benchmark-and-record-the-host).
Reserve the GPU for these checks. Use Python 3.12 or newer and a fresh PowerShell
session at the root of a clean checkout. Repeat the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in that session.
It sets `VK_ADD_LAYER_PATH`. Without that path, Vulkan can run without its
validation layers and report no error.

## Build the external caller

Use the same [caller](../fixtures/large_mesh.jai) and
[generated scene](../fixtures/large_mesh_scene.jai) for both builds. Keep the
caller outside the extracted checkout. Build the matching shaders beside the
caller binaries. No game files are needed.

```powershell
$ErrorActionPreference = 'Stop'
$run = (New-Item -ItemType Directory -Path "verification/runs/issue-53/$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$stage = (New-Item -ItemType Directory -Path "$run/clean copy").FullName
$caller = (New-Item -ItemType Directory -Path "$run/outside caller").FullName
git rev-parse HEAD | Set-Content "$run/revision.txt"
git archive --format=tar -o "$run/source.tar" HEAD
if ($LASTEXITCODE) { throw 'Archive failed' }
tar.exe -xf "$run/source.tar" -C $stage
if ($LASTEXITCODE) { throw 'Extraction failed' }
Set-Location -LiteralPath $stage
Copy-Item -Path verification/fixtures/large_mesh*.jai,verification/fixtures/renderer_check.jai -Destination $caller
Copy-Item -LiteralPath verification/fixtures/capture -Destination $caller -Recurse
foreach ($backend in 'vulkan','d3d12') {
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $caller
    if ($LASTEXITCODE) { throw 'Shader build failed' }
    Push-Location -LiteralPath $caller
    jaic large_mesh.jai -import_dir "$stage/modules" -o -exe "large_mesh-$backend.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw 'Caller build failed' }
    Pop-Location
    foreach ($size in 'small','large') {
        & "$caller/large_mesh-$backend.exe" describe $size
        if ($LASTEXITCODE) { throw 'Input generation failed' }
    }
}
Get-ChildItem -LiteralPath $caller -Recurse -File | Get-FileHash
```

Compare the counts, bounds and FNV-1a 64-bit hashes across the two builds.
Hash each array in memory order. The vertex format uses five float32 values
and each index is a u32. The camera uses twelve float32 values. The material
uses six opaque RGBA texels, nearest sampling, white tint and identity transform.

| Size | Grid cells | Vertices | Indices | Triangles | Mesh bytes |
| --- | --- | ---: | ---: | ---: | ---: |
| small | 192 by 126 | 24,519 | 145,164 | 48,388 | 1,071,036 |
| large | 1,536 by 1,008 | 1,550,841 | 9,289,740 | 3,096,580 | 68,175,780 |

## Verify two frames and the native work

```powershell
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:SDL_WINDOW_ACTIVATE_WHEN_RAISED = '0'
$env:VK_LOADER_LAYERS_DISABLE = $null
foreach ($backend in 'vulkan','d3d12') {
    $env:VK_INSTANCE_LAYERS = $null
    $env:MRKN_D3D12_DEBUG = $null
    if ($backend -eq 'vulkan') {
        $env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
        $env:VK_LAYER_VALIDATE_SYNC = '1'
        $env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
        $env:VK_APIDUMP_DETAILED = 'true'
        $env:VK_APIDUMP_FLUSH = 'true'
    } else {
        $env:MRKN_D3D12_DEBUG = '1'
    }
    $exe = "$caller/large_mesh-$backend.exe"
    $out = (New-Item -ItemType Directory -Path "$run/$backend").FullName
    foreach ($size in 'small','large') {
        & { $ErrorActionPreference = 'Continue'; & $exe check $size $out > "$out/$size.log" 2>&1 }
        if ($LASTEXITCODE) { throw "Check $out/$size.log" }
    }
    & $exe time small
    if ($LASTEXITCODE -ne 1) { throw 'Expected rejection with diagnostics enabled' }
}
Get-FileHash "$run/vulkan/*.bmp","$run/d3d12/*.bmp"
```

Expect `PASS grid check` and two exact 921,600-pixel matches per size.
Check the requested renderer and [diagnostics](renderers.md#inspect-diagnostics).
Check both Vulkan logs for `Current Validation Enabled`, `Synchronization` and
`Object lifetime`. Missing layer evidence leaves verification incomplete.
The caller zeroes all three input arrays after their respective uploads.
It releases the vertex and index arrays before the first draw.

Open frames 1 and 9. Match all RGB values across sizes and APIs for each frame.
The border changes from (17, 24, 39) to (39, 17, 24) to expose stale captures.
The camera at the origin looks down negative Z with Y up, vertical field of
view 90 degrees, near 1 and far 1,000. At Z = -360, one unit covers one pixel.
The grid extends from (-576, -315) to (576, 315). Expect the six colors below
in columns 64 to 1215 and rows 45 to 674 at 1280 by 720, counting from zero.

| Rows | 64 to 447 | 448 to 831 | 832 to 1215 |
| --- | --- | --- | --- |
| 45 to 359 | (221, 65, 46) | (28, 175, 117) | (44, 105, 231) |
| 360 to 674 | (67, 46, 98) | (253, 205, 54) | (31, 194, 205) |

Two squares precede the grid in the same index stream at Z = -180.
Depth must preserve the counterclockwise yellow square in columns 144 to 303,
rows 130 to 289. Back-face culling must leave blue in columns 976 to 1135
on the same rows, where the second square winds clockwise.

Inspect `vkCmdDrawIndexed` and [trace Direct3D 12](geometry.md#check-native-work-and-lifetimes)
at `DrawIndexedInstanced`. Expect nine successful presents, one indexed draw per
frame, the index count above, one instance and zero offsets in each draw.
Match the same buffer and index binding on every frame. Record presentation
mode, memory type, heap flags, resource size and allocation size when available.
Record the actual host copy lengths in a disposable diagnostic build. Expect
20 bytes per vertex, four per index and two 12-byte texture rows uploaded once.
Report allocation and row padding separately. CPU copy lengths cannot measure
GPU bus traffic. Compare diagnostic images with the originals.

In a disposable copy of the scene replace `row * stride` in the assignment to
`top` with `(row % (rows * 7 / 8)) * stride`. Rebuild and trace `check large`
on both APIs in fresh directories. The final eighth of the grid now repeats
the first rows. Require exit 1 and background at (64, 596) instead of
(67, 46, 98), still with one draw of 9,289,740 indices and one instance.
Repeat the original checks before timing.

## Save the optimized intervals

Use the original optimized binaries without instrumentation. Verify the same
hashes and check the [Vulkan loader](benchmark.md#measure-without-tracing).
Keep the windows visible. This standalone run uses the quad benchmark's
nonactivating windows. Record the observed foreground count per launch.

```powershell
$env:VK_INSTANCE_LAYERS = $null
$env:VK_APIDUMP_DETAILED = $null
$env:VK_APIDUMP_FLUSH = $null
$env:VK_LAYER_VALIDATE_SYNC = $null
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = $null
$env:VK_LOADER_DEBUG = $null
$env:VK_LOADER_LAYERS_DISABLE = '~all~'
$env:MRKN_D3D12_DEBUG = $null
foreach ($n in 1..5) {
    $apis = if ($n % 2) { 'vulkan','d3d12' } else { 'd3d12','vulkan' }
    $sizes = if ($n % 2) { 'small','large' } else { 'large','small' }
    foreach ($backend in $apis) {
        foreach ($size in $sizes) {
            $log = "$run/$backend-$size-$n.log"
            & "$caller/large_mesh-$backend.exe" time $size | Set-Content -Encoding UTF8 -LiteralPath $log
            if ($LASTEXITCODE) { throw "Timing failed. Check $log" }
        }
    }
}
python verification/large_mesh.py $run
if ($LASTEXITCODE) { throw 'Invalid grid measurements' }
```

Retain all 20 launches with 30 warmups and 120 measured frames each.
The [report](../large_mesh.py) checks the input hashes, overwritten bytes,
renderer, intervals, frame IDs and draw counts. For each backend and size,
use five distinct launch logs. The report compares every line, ignoring line
endings and the UTF-8 byte order mark. Equal medians or individual samples
are valid. Distinct logs alone cannot prove that five processes ran.

Tick counts and timer frequency must fit signed 64-bit integers. Setup and
submission may take zero ticks. Frame duration and frequency must be positive.
Current and peak working sets must fit unsigned 64-bit integers. Both must be
positive and the peak must cover the current value.

Try each failure on a fresh copy of the log directory. Remove the last frame
from one log. In another copy, replace `d3d12-large-5.log` with a copy of
`d3d12-large-1.log`. In a third, change the mesh setup time to
`9223372036854775808`. Require a nonzero exit and the reason for each failure.
Confirm the originals still pass.

Keep generation, window creation, renderer startup with texture upload and
mesh creation separate. Peak working set covers the process through the last
frame. The CPU submission interval spans `begin_mode_3d` through `end_mode_3d`.
The whole frame spans `begin_frame` through `end_frame`, including presentation.
Both intervals exclude polling, captures and reporting. Convert counter ticks
to milliseconds using `1000 × ticks / frequency`. The median averages ranks
60 and 61. Nearest-rank p95 and p99 use ranks 114 and 119. Inspect the median,
minimum, maximum and spread across the five launches.

A refresh-limited frame can hide mesh costs. Keep these observations separate
from [paired release comparisons](../../brain/Plans/Release-2.md#performance-comparisons).
Preserve the logs and captures locally. Close the session to clear diagnostics.
