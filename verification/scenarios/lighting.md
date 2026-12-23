# Verify directional mesh lighting on Windows

Use the [R2 Vulkan checklist](release-2.md) and the
[Jacket, SDL3 and Vulkan setup](../../README.md#build-the-standalone-consumer).
Run from the repository root with a connected Windows x64 desktop at 100% scale.
Leave the fixture visible until it closes.

## Run the pixel and resource checks

```powershell
$run = (New-Item -ItemType Directory "verification/runs/lighting-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$vk = (New-Item -ItemType Directory "$run/vulkan").FullName
$d3d = (New-Item -ItemType Directory "$run/d3d12").FullName
foreach ($backend in 'vulkan', 'd3d12') {
    $output = if ($backend -eq 'vulkan') { $vk } else { $d3d }
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $output
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/lighting.jai -import_dir modules -exe "$output/lighting.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
}
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
& "$vk/lighting.exe" $vk > "$vk/fixture.log" 2>&1
if ($LASTEXITCODE) { throw "Check $vk/fixture.log" }
python -B verification/lighting.py vulkan $vk
if ($LASTEXITCODE) { throw 'Vulkan pixels differ from the declared oracle' }
$env:MRKN_D3D12_DEBUG = '1'
& "$d3d/lighting.exe" $d3d > "$d3d/fixture.log" 2>&1
if ($LASTEXITCODE) { throw "Check $d3d/fixture.log" }
python -B verification/lighting.py d3d12 $d3d
if ($LASTEXITCODE) { throw 'Direct3D 12 unsupported frame differs' }
```

The [fixture](../fixtures/lighting.jai) uses an indexed surface with
flat patches, a smooth two-segment strip and a reverse-wound face. It
uploads each lit vertex once and draws the group as a single material.
The [oracle](../lighting.py) allows one code value per shaded channel,
zero for the background, overlay and depth triangles. It compares all
pixels across the equivalent scenes except their 4 by 4 presentation
markers. Inspect the captures as well as the oracle output.

| Capture | Samples and expected result |
| --- | --- |
| `scalar.bmp` | At `(48, 111)`, `(96, 128)` and `(141, 126)` expect `(200, 80, 80)`, `(50, 20, 20)` and `(170, 68, 68)`. The normals point toward, away from and obliquely toward the light. The texture and tint give a base color of `(200, 80, 80)`. |
| `scalar.bmp` | On the curved strip at `(178, 128)` and `(198, 128)` expect `(193, 77, 77)` and `(156, 62, 62)`. The oracle intersects the camera ray with each strip segment before interpolating its endpoint normals. |
| `scalar.bmp` | The reverse-wound face leaves `(128, 192)` at the background. The larger purple triangle appears at `(48, 90)` but depth hides it at `(48, 111)`. The nearer pink triangle appears at `(92, 115)` and the overlay covers `(146, 126)`. |
| `unlit.bmp` | The same face centers all show the original tinted RGB without lighting. |
| `camera.bmp` | A tilted camera repositions the three flat patches to `(64, 128)`, `(102, 128)` and `(141, 128)` and preserves their lighting. |
| `rotated-scaled.bmp` | The rotated mesh is stretched by 2, 0.75 and 0.5 along its local axes. Its oblique normal becomes proportional to `(1.2, 0, 1.1)` in world space. Expect `(151, 61, 61)` at `(138, 128)`. |
| `reflected.bmp` | Reflection culls the original front faces. The reversed face is visible and lit at `(128, 192)`. |
| `split.bmp` | The draw splits at 1,024 copies. The differently tinted copy at index 1,024 shows `(63, 85, 69)` at `(100, 70)`. The same pixels must survive culling and release before submission. |
| `unsupported.bmp` | Direct3D 12 diagnoses unsupported directional lighting for upload and draw. Only the background and 2D presentation marker are visible. |

Inspect the native trace for `vkCmdDrawIndexed` with 36 indices. The
scalar scene submits three indexed calls with one instance each. The
grouped and culled scenes submit one textured instance and two solid
instances, in two calls. The depth triangles and 2D overlay contribute
two nonindexed draws in each scene. The split scene submits 1,024 and
one indexed instance. Its culled counterpart submits two in one call.

The invalid normal cases and bad index must finish before the first mesh
allocation. Look for two lit 848-byte vertex/index buffers over the
fixture lifetime and one unlit 584-byte buffer. The diagnostic for an
invalid instance in a group applies even when that instance is offscreen.
Each failure leaves the original draw count and pixels intact. Check that
the stale handle cannot draw again. Match the successful fence waits to
buffer and texture destruction for queued and submitted releases, and
verify that the instance is destroyed. Review the log for validation
warnings, errors and synchronization hazards.

## Verify the largest unlit vertex index

Each run needs about 640 MiB for the unlit input and its upload, plus
renderer memory. Compile and run the probe with the shaders built above.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    $output = if ($backend -eq 'vulkan') { $vk } else { $d3d }
    jaic verification/fixtures/lighting/capacity.jai -import_dir modules -exe "$output/capacity.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Capacity build failed for $backend" }
    & "$output/capacity.exe" "$output/capacity.bmp"
    if ($LASTEXITCODE) { throw "Capacity fixture failed for $backend" }
}
if ((Get-FileHash "$vk/capacity.bmp").Hash -ne (Get-FileHash "$d3d/capacity.bmp").Hash) {
    throw 'Unlit capacity capture differs between backends'
}
```

Expect both captures to match all 65,536 reference pixels. The single
triangle uses the last vertex of a 16,777,216-vertex unlit upload.
The probe also rejects one vertex beyond that limit and index data that
would take the combined allocation above 1 GiB.

## Exercise shader package failure

In a disposable Vulkan fixture package, remove only `lighting.sha256`.
Running the lit fixture must fail at presentation with a diagnostic naming
the manifest and module before submitting a draw. Repeat with a 64-byte
manifest containing only zeros. The diagnostic must name the mismatched
module and manifest. The unlit [mesh fixture](mesh.md) in the same
package must still match its images. Restore the manifest and repeat the
lit capture successfully. See the [shader checks](shaders.md) for rebuild
failures and digest verification.

## Run the standalone scene

```powershell
$consumer = Join-Path $PWD "build/lighting-consumer-$([guid]::NewGuid().ToString('N'))"
powershell.exe -NoProfile -File tools/build-project.ps1 -Source examples/external/lighting/main.jai -Backend vulkan -OutputDirectory $consumer
if ($LASTEXITCODE) { throw 'Standalone build failed' }
& "$consumer/main.exe"
& "$consumer/main.exe" unlit
```

On each run the mint upper half and blue lower half share the same curved
surface. Inspect the horizontal shading gradient in the lit frame and the
flat bands in the unlit frame. Close both windows with Escape or the
close button. Preserve the build commands, logs, device and driver
information, the frame and trace evidence, and the revision.

## Preserve the comparison inputs

[Matched workloads](../fixtures/lighting_workload.jai) submit the same
indexed scene, texture, tint, camera and 1,025 transforms in both modes.
Use one Vulkan build, with arguments `lit` and `unlit` in separate launches.
Both render 120 frames with two native draws per frame. The workloads
produce no timing verdict. Full comparisons belong to [R2b](../../brain/Plans/Release-2b.md).

```powershell
jaic verification/fixtures/lighting_workload.jai -import_dir modules -o -exe "$vk/lighting_workload.exe"
if ($LASTEXITCODE) { throw 'Lighting workload build failed' }
& "$vk/lighting_workload.exe" lit
& "$vk/lighting_workload.exe" unlit
```
