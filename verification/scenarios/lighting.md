# Verify directional mesh lighting on Windows

Use the [R2 Vulkan checklist](release-2.md) for R2 and the
[Windows checklist](windows.md) for R2b. Follow the
[Jacket, SDL3 and Vulkan setup](../../README.md#build-the-standalone-consumer)
and enable the [Direct3D 12 debug layer](../../modules/mrknlib/renderers.md#direct3d-12).
Start from the repository root in a fresh PowerShell session with a connected
Windows x64 desktop at 100% scale. Leave each fixture visible until it closes.

## Run the pixel and resource checks

```powershell
$python = 'verification/.venv/Scripts/python.exe'
$run = (New-Item -ItemType Directory "verification/runs/lighting-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    $output = (New-Item -ItemType Directory "$run/$backend").FullName
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $output
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/lighting.jai -import_dir modules -exe "$output/lighting.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$output/lighting.exe" $output > "$output/fixture.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/fixture.log" }
    & $python -B verification/lighting.py $output
    if ($LASTEXITCODE) { throw "The $backend pixels differ from the declared oracle" }
}
```

The [fixture](../fixtures/lighting.jai) uses an indexed surface with
flat patches, a smooth two-segment strip and a reverse-wound face. It
uploads each lit vertex once and draws the group as a single material.
Both renderers draw every scene and must meet the same expected colors.
The [oracle](../lighting.py) allows one code value per shaded channel,
zero for the background, overlay and depth triangles. It compares all
pixels across the equivalent scenes except their 4 by 4 presentation
markers. Inspect the captures from both renderers as well as the oracle output.

| Capture | Samples and expected result |
| --- | --- |
| `scalar.bmp` | At `(48, 104)`, `(96, 128)` and `(141, 126)` expect `(200, 80, 80)`, `(50, 20, 20)` and `(170, 68, 68)`. The normals point toward, away from and obliquely toward the light. The texture and tint give a base color of `(200, 80, 80)`. |
| `scalar.bmp` | On the curved strip at `(178, 128)` and `(198, 128)` expect `(193, 77, 77)` and `(156, 62, 62)`. The oracle intersects the camera ray with each strip segment before interpolating its endpoint normals. |
| `scalar.bmp` | The reverse-wound face leaves `(128, 192)` at the background. The larger purple triangle appears at `(48, 90)`, but the lit patch hides it at `(48, 104)`. The nearer pink triangle appears at `(92, 115)` and the overlay covers `(146, 126)`. |
| `unlit.bmp` | The same face centers all show the original tinted RGB without lighting. |
| `camera.bmp` | A tilted camera repositions the three flat patches to `(64, 128)`, `(102, 128)` and `(141, 128)` and preserves their lighting. |
| `rotated-scaled.bmp` | The rotated mesh is stretched by 2, 0.75 and 0.5 along its local axes. Its oblique normal becomes proportional to `(1.2, 0, 1.1)` in world space. Expect `(151, 61, 61)` at `(138, 128)`. |
| `reflected.bmp` | Reflection culls the original front faces. The reversed face is visible and lit at `(128, 192)`. |
| `split.bmp` | The draw splits at 1,024 copies. The differently tinted copy at index 1,024 shows `(63, 85, 69)` at `(100, 70)`. The same pixels must survive culling and release before submission. |
| `defaults.bmp` | The default light, tint and texture give `(255, 255, 255)`, `(51, 51, 51)` and `(214, 214, 214)` at `(48, 128)`, `(96, 128)` and `(141, 128)`. |
| `banked.bmp` | Reverse-wound patches are mirrored in X, then rotated about Z by 30 degrees on the left and -30 degrees on the right. The world light stays fixed. Expect `(103, 41, 41)` around `(64, 80)` and `(167, 67, 67)` around `(192, 80)`. The samples near the tips and outside the edges detect a rotation in the wrong direction. |
| `banked.bmp` | A mirrored patch with ordinary winding at `(64, 176)` and an unmirrored patch with reversed winding at `(192, 176)` are culled. Both areas stay at the background. |
| `shadow.bmp` | A white texture with tint 203 and ambient 0.3 gives `(61, 61, 61)` at `(96, 128)`, where the patch faces away from the light. The facing patch shows 203 at `(48, 128)`. See the [encoded color example](../../modules/mrknlib/lighting.md#light-and-transforms). |
| `interleaved.bmp` | Unlit and lit groups alternate with six different tints. Each group must read its own instance data. Two later lit copies are magenta, one behind a lit copy and one behind an unlit copy. No sample may show them. |
| `recovered.bmp` | The same window rejects three bad uploads, then draws a valid mesh whose normals have lengths from 1e-30 to 1e30. The patches and strip match the colors in `scalar.bmp`. |

A zero normal, a nonfinite normal and a bad index must fail before the
first mesh allocation and leave the renderer inactive. The same failures
on the live window allocate nothing. The upload also leaves the
caller's vertices unchanged. The diagnostic for an invalid instance in a
group applies even when that instance is offscreen. A lit handle cannot
draw or release an unlit mesh, or the reverse. Each failure leaves the
original draw count and pixels intact. The stale handle cannot draw again.

## Verify the largest unlit vertex index

Each run needs about 640 MiB for the unlit input and its upload, plus
renderer memory. Compile and run the probe with the shaders built above.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    $output = "$run/$backend"
    jaic verification/fixtures/lighting/capacity.jai -import_dir modules -exe "$output/capacity.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Capacity build failed for $backend" }
    & "$output/capacity.exe" "$output/capacity.bmp" > "$output/capacity.log" 2>&1
    if ($LASTEXITCODE) { throw "Capacity fixture failed for $backend" }
}
if ((Get-FileHash "$run/vulkan/capacity.bmp").Hash -ne (Get-FileHash "$run/d3d12/capacity.bmp").Hash) {
    throw 'Unlit capacity capture differs between backends'
}
```

Expect both captures to match all 65,536 reference pixels. The single
triangle uses the last vertex of a 16,777,216-vertex unlit upload.
The probe also rejects one vertex beyond that limit and index data that
would take the combined allocation above 1 GiB.

## Exercise shader package failure

Run each fault in its own copy of the package above.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    $folder, $type = if ($backend -eq 'vulkan') { 'shaders', 'spv' } else { 'dxil', 'dxil' }
    $vertex, $fragment, $manifest = "lit_mesh.vert.$type", "lit_mesh.frag.$type", 'lighting.sha256'
    $faults = @(
        @('manifest-missing', $manifest, '', "missing or invalid {0}$manifest for {0}$vertex"),
        @('manifest-short', $manifest, 63, "missing or invalid {0}$manifest for {0}$vertex"),
        @('manifest-zeroed', $manifest, 64, "{0}$vertex does not match {0}$manifest"),
        @('vertex-missing', $vertex, '', "could not load {0}$vertex"),
        @('vertex-replaced', $vertex, "instances.vert.$type", "{0}$vertex does not match {0}$manifest"),
        @('fragment-missing', $fragment, '', "could not load {0}$fragment"),
        @('fragment-replaced', $fragment, "mesh.frag.$type", "{0}$fragment does not match {0}$manifest")
    )
    foreach ($fault in $faults) {
        $name, $file, $replacement, $diagnostic = $fault
        $package = (New-Item -ItemType Directory "$run/$name-$backend").FullName
        Copy-Item "$run/$backend/*" -Destination $package -Recurse -Exclude *.bmp, *.log
        $target = "$package\$folder\$file"
        Move-Item -LiteralPath $target "$target.held"
        if ($replacement -is [int]) { [IO.File]::WriteAllBytes($target, (New-Object byte[] $replacement)) }
        elseif ($replacement) { Copy-Item "$package\$folder\$replacement" $target }
        & "$package/lighting.exe" $package ($diagnostic -f "$package\$folder/") $target > "$package/fixture.log" 2>&1
        if ($LASTEXITCODE) { throw "Check $package/fixture.log" }
        & $python -B verification/lighting.py $package --recovery package
        if ($LASTEXITCODE) { throw "The $name pixels are wrong on $backend" }
    }
}
```

The first lit presentation must name the faulty file and submit no draws.
The fixture then draws the unlit surface from the same package,
restores the file and draws the original lit mesh. Inspect
`unlit-only.bmp` and `recovered.bmp`. See the [shader checks](shaders.md)
for rebuild failures and digest verification.

## Run the standalone scene

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    $consumer = Join-Path $PWD "build/lighting-consumer-$([guid]::NewGuid().ToString('N'))"
    powershell.exe -NoProfile -File tools/build-project.ps1 -Source examples/external/lighting/main.jai -Backend $backend -OutputDirectory $consumer
    if ($LASTEXITCODE) { throw "Standalone build failed for $backend" }
    & "$consumer/main.exe" > "$run/$backend/standalone-lit.log" 2>&1
    if ($LASTEXITCODE) { throw "The lit scene failed on $backend" }
    & "$consumer/main.exe" unlit > "$run/$backend/standalone-unlit.log" 2>&1
    if ($LASTEXITCODE) { throw "The unlit scene failed on $backend" }
}
```

On each run the mint upper half and blue lower half share the same curved
surface. Inspect the horizontal shading gradient in the lit frame and the
flat bands in the unlit frame. Close each window with Escape or the
close button. Preserve the build commands, logs, device and driver
information, the captures and the revision.

## Preserve the comparison inputs

[Matched workloads](../fixtures/lighting_workload.jai) submit the same
indexed scene, texture, tint, camera and 1,025 transforms in both modes.
Use one build per renderer, with arguments `lit` and `unlit` in separate launches.
Both render 120 frames with two native draws per frame. The workloads
produce no timing verdict. Full comparisons belong to [R2b](../../brain/Plans/Release-2b.md).

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    $output = "$run/$backend"
    jaic verification/fixtures/lighting_workload.jai -import_dir modules -o -exe "$output/lighting_workload.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Lighting workload build failed for $backend" }
    foreach ($mode in 'lit', 'unlit') {
        & "$output/lighting_workload.exe" $mode > "$output/workload-$mode.log" 2>&1
        if ($LASTEXITCODE) { throw "Check $output/workload-$mode.log" }
    }
}
```
