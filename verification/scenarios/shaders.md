# Verify the SPIR-V and DXIL builds

Use Windows x64 with the [Vulkan SDK setup](../../README.md#set-up-window-and-graphics-tools).
The build checks need only the SDK tools. Start in a disposable copy
without a `build` folder. Repeat in a second copy whose path contains
a space. The final pixel check also requires the
[Windows build tools](../../README.md#build-the-standalone-consumer)
and a connected desktop.

Use the [package scenario](package.md) for a read-only library, an explicit
output root, and runtime failures after relocation.

## Check the compiler and modules

Run these commands in PowerShell from each copy's root.

```powershell
Get-Command dxc.exe -All
powershell.exe -NoProfile -File tools\build-shaders.ps1
$LASTEXITCODE
```

Expect exit code `0`, the selected DXC path and version, `tint.hlsl`,
and nineteen validated modules. Compare the printed inputs, entry points,
and profiles with the [shader interface](../../shaders/README.md).

```powershell
$stages = 'rectangle.vert', 'rectangle.frag', 'sprite.vert', 'sprite.frag'
$stages += 'triangle.vert', 'triangle.frag', 'mesh.vert', 'instances.vert', 'mesh.frag'
$effects = 'rectangle.effect.frag', 'sprite.effect.frag'
$lighting = 'lit_mesh.vert', 'lit_mesh.frag'
$filtering = 'mesh.filtered.frag', 'lit_mesh.filtered.frag'
$colored = 'colored_mesh.vert', 'colored_instances.vert', 'colored_mesh.frag', 'colored_mesh.filtered.frag'
foreach ($stage in $stages + $effects + $lighting + $filtering + $colored) {
    $module = "build\shaders\$stage.spv"
    spirv-val.exe --target-env vulkan1.0 $module
    if ($LASTEXITCODE) { throw "Invalid $module" }
    spirv-dis.exe $module
    if ($LASTEXITCODE) { throw "Cannot disassemble $module" }
}
$sets = @{ defaults = $stages; effects = $effects; lighting = $lighting; filtering = $filtering; 'vertex-colors' = $colored }
foreach ($name in $sets.Keys) {
    $sums = foreach ($stage in $sets[$name]) {
        (Get-FileHash -LiteralPath "build\shaders\$stage.spv").Hash
    }
    $manifest = (Resolve-Path "build\shaders\$name.sha256" -ErrorAction Stop).Path
    $actual = [BitConverter]::ToString([IO.File]::ReadAllBytes($manifest)).Replace('-', '')
    if ($actual -ne ($sums -join '')) { throw "Wrong $name digests" }
}
Get-FileHash build\shaders\*
```

Each validation must exit `0`. Compare the module hashes across copies
built with the same compiler and options. Check each disassembly for
`main` in the correct stage.

- The rectangle and sprite vertex shaders take two floats at locations
  0 and 2 and four floats at locations 1 and 3. Trace the color through
  location 0 between stages to the fragment output at location 0.
- The triangle vertex shader takes four floats each at locations 0 and 1.
  Check that it preserves the full clip position, including Z and W.
  Trace the flat color through location 0 to fragment output 0.
  Neither triangle stage uses a descriptor or push constant.
- The mesh vertex shader takes three floats at location 0 and two at
  location 1. Check the five push constant vectors at byte offsets 16,
  32, 48, 64 and 80. Trace the first four into the clip position and
  the fifth into flat tint at location 1. UV at location 0 must keep
  perspective interpolation. In the fragment shader, check set 0,
  binding 0 and specialization constant 0 as for sprites. Trace a
  clamped texel fetch at mip 0 and the tinted RGB with alpha one.
- In `instances.vert`, expect the same XYZ and UV inputs and the same
  outputs as in `mesh.vert`. Check for five additional four-float
  inputs at locations 2 through 6 and no descriptors or push constants.
  Trace locations 2 through 5 into the clip position in column order.
  Check that location 6 supplies the flat tint.
- Check the lit vertex shader's twelve input locations against the
  [lighting bindings](../../shaders/README.md#directional-mesh-lighting).
  Normals and UVs must use perspective interpolation through the lit
  fragment inputs. Tint and light are flat. The fragment retains the
  ordinary texture binding and mip-zero lookup.
- In both filtered fragments, expect the same image and target alpha
  bindings as the ordinary variants, a sampler at set 1, binding 0,
  and `OpImageSampleImplicitLod`. The UV, tint, normal and light
  interfaces each match the corresponding ordinary fragment.
- Check the `rectangle` vertex shader for unsigned specialization
  constants 0 and 1. These supply the drawable dimensions. Verify that
  both default to zero and select one unit per pixel for a render
  target. Check that locations 1 and 2 between stages carry flat values.
  In the fragment shader, trace `FragCoord` through the distance check.
  Expect a discard path for samples inside the hole or outside the circle.
- Check the sprite shaders for texel coordinates at location 1 between stages
  and flat bounds at location 2. The sprite fragment shader must read
  set 0, binding 0, fetch a single texel inside the bounds at mip level
  0, and multiply its RGBA channels by the vertex tint. For both sprite
  fragments, trace unsigned specialization constant 0. Its default
  value of zero keeps uploaded RGB intact. A value of one selects
  division by nonzero alpha and clamping before the tint.
- In both effect fragments find one push constant with four 32-bit
  floats at offset 0. Trace the tint multiplication after coverage or
  the tinted texel fetch. Expect no descriptors in either solid stage
  and only the original image in both sprite fragments. The ordinary
  rectangle and sprite stages must still work without push constants.

If both SDK compilers are available, open a separate PowerShell session.
Keep both SDKs on `PATH` with the Windows SDK first. Run the build again
with `$env:VULKAN_SDK = $null` in that session. The Windows SDK DXC
1.8.2502.11 fails the SPIR-V probe. Expect the build to skip it, select
the Vulkan SDK DXC 1.10.0.5607, and validate all nineteen modules. Close that session.

Compile all nine 3D stages to DXIL as a separate source check.
Expect all nine builds to succeed.

```powershell
$geometry = 'triangle.vert', 'triangle.frag', 'mesh.vert', 'instances.vert', 'mesh.frag'
foreach ($stage in $geometry + $lighting + $filtering) {
    $profile = if ($stage.EndsWith('.vert')) { 'vs_6_0' } else { 'ps_6_0' }
    dxc.exe -WX -E main -T $profile "shaders\$stage.hlsl" -Fo "build\$stage.dxil"
    if ($LASTEXITCODE) { throw "DXIL build failed for $stage" }
    dxc.exe -dumpbin "build\$stage.dxil"
    if ($LASTEXITCODE) { throw "Cannot inspect $stage" }
}
```

Compare each vertex output signature with its pixel input signature.
Check semantic, index, register, mask, float type and interpolation
on both sides. Expect `SV_Position` at register 0. Check `COLOR` index 0
for four channels and `nointerpolation` at register 1 for triangles
and register 2 for meshes. The mesh pixel shader uses only RGB.
Check mesh `TEXCOORD` index 0 at register 1 for two linear channels.
Expect an 80-byte vertex constant buffer at `b0` for `mesh.vert`.
For `instances.vert`, expect no constant buffer. Check the four-float
`INSTANCE` inputs with indices 0 to 3 in registers 2 to 5, then
four-float `COLOR` index 0 in register 6. Both vertex shaders feed
`mesh.frag`, which reads a texture at `t0` and four unsigned integers
in a pixel constant buffer at `b1`. `mesh.filtered.frag` has the same inputs
and adds a sampler at `s0`.

For `lit_mesh.vert`, expect no constant buffer and twelve inputs in
registers 0 through 11, in the order of the
[lit DXIL bindings](../../shaders/README.md#dxil-stage-bindings).
`POSITION`, `NORMAL` and `INSTANCE` indices 4 to 6 have three floats.
`TEXCOORD` has two and the others have four. The vertex outputs and the inputs
of both lit pixel shaders use registers 0 through 4 for `SV_Position`,
`TEXCOORD` 0, `COLOR` 0, `NORMAL` 0 and `TEXCOORD` 1. The UV and normal are
linear. The tint and light are `nointerpolation`. Both lit pixel shaders read
`t0` and `b1`, and the filtered one adds `s0`. In each vertex listing, check
that a single negation supplies the Y component of `SV_Position`.

To check that you can detect a mismatch, remove only the
`SV_Position` parameter from `mesh.frag.hlsl` in the disposable copy.
Repeat the DXIL commands. The pixel shader still compiles, but
`TEXCOORD` and `COLOR` now use registers 0 and 1. Reject both mesh pairs.
Restore the parameter and verify the signatures again. Repeat with
`lit_mesh.frag.hlsl` and reject both lit pairs.

## Build the full DXIL set

In both copies, keep the SPIR-V files from the default build. Run the
Direct3D 12 build with the same compiler. Check the log for its version,
the entry point `main`, the profiles `vs_6_0` and `ps_6_0`, and the inputs,
including the effect and shared headers.

```powershell
$before = (Get-ChildItem build\shaders | Sort-Object Name | Get-FileHash).Hash
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12
if ($LASTEXITCODE) { throw 'DXIL build failed' }
foreach ($stage in $stages + $effects + $lighting + $filtering + $colored) {
    & "$env:VULKAN_SDK\Bin\dxc.exe" -dumpbin "build\dxil\$stage.dxil"
    if ($LASTEXITCODE) { throw "Cannot inspect $stage" }
}
foreach ($set in $sets.Keys) {
    $sums = foreach ($stage in $sets[$set]) {
        (Get-FileHash -LiteralPath "build\dxil\$stage.dxil").Hash
    }
    $manifest = (Resolve-Path "build\dxil\$set.sha256" -ErrorAction Stop).Path
    $actual = [BitConverter]::ToString([IO.File]::ReadAllBytes($manifest)).Replace('-', '')
    if ($actual -ne ($sums -join '')) { throw "Wrong DXIL digests for $set" }
}
$after = (Get-ChildItem build\shaders | Sort-Object Name | Get-FileHash).Hash
if (Compare-Object $before $after) { throw 'DXIL build changed SPIR-V files' }
Get-FileHash build\dxil\*
```

Compare all nineteen DXIL hashes between copies. Check the 3D signatures above
and the rectangle and sprite signatures against the [DXIL bindings](../../shaders/README.md#dxil-stage-bindings).
Expect drawable dimensions at vertex `b0` for rectangles, a texture at
`t0` and parameters at pixel `b1` for sprites, and effect parameters
at pixel `b0` for both effect variants. These checks cover the compiled
shaders. Compare rendered pixels on both backends in the
[2D checks](drawing.md) and [3D checks](geometry.md).

Repeat the next two failure checks for DXIL. Pass `-Backend d3d12` to
each build, change the output folder to `build\dxil` and use `.dxil`
in place of `.spv`. Expect DXC to reject the Vulkan push constant
attribute as ignored under `-WX`. Keep the other failure and recovery checks.
The ordinary, lighting and filtering modules and their manifests must survive
a rejected effect. Verify that the SPIR-V hashes remain unchanged when testing
a DXIL failure.

To check that the shared sources stay free of Vulkan attributes, remove the
`__spirv__` guard around `[[vk::binding(0, 1)]]` in `mesh_texture.hlsli`
in the disposable copy. The DXIL build must reject the ignored attribute and
leave no filtering or effect files. The SPIR-V build must still pass.
Restore the file.

## Reject a broken rebuild

In a disposable copy that just passed, keep all outputs in place.
Break each ordinary fragment shader and the instanced vertex shader
in turn. The mesh fragment failure checks that a late error leaves
no partial build.

```powershell
foreach ($stage in 'rectangle.frag', 'sprite.frag', 'triangle.frag', 'instances.vert', 'mesh.frag') {
    $semantic = if ($stage.EndsWith('.vert')) { 'SV_Position' } else { 'SV_Target0' }
    $broken = "float4 main() : $semantic { return missing_color; }"
    $source = (Resolve-Path "shaders\$stage.hlsl").Path
    $original = [IO.File]::ReadAllBytes($source)
    try {
        Set-Content -LiteralPath $source -Value $broken -Encoding ASCII
        powershell.exe -NoProfile -File tools\build-shaders.ps1
        if (!$LASTEXITCODE) { throw "Accepted invalid $source" }
        if (Get-ChildItem build\shaders) { throw 'Found stale shader output' }
    } finally {
        [IO.File]::WriteAllBytes($source, $original)
    }
    powershell.exe -NoProfile -File tools\build-shaders.ps1
    if ($LASTEXITCODE) { throw "Rebuild failed after restoring $source" }
    Get-FileHash build\shaders\*
}
```

Each failed build must exit nonzero. Check that the diagnostic names
the stage, the changed file and `missing_color` on line 1.
Expect an empty shader output folder after each failure. Each successful
retry must restore all nineteen hashes for the selected backend.

To exercise the separate lighting set, repeat the failure with
`lit_mesh.frag.hlsl`. Expect the nine validated ordinary modules and
`defaults.sha256` to remain, with neither lighting module or manifest
present. Restore the file and check the lighting manifest again.

Break `mesh.filtered.frag.hlsl` and then `lit_mesh.filtered.frag.hlsl` in the
same way. Expect the ordinary and lighting sets and their manifests to
remain. Restore each file and compare all nineteen hashes after rebuilding.

## Reject an incompatible effect

Use a fresh file in the disposable copy. Read a real texel so that
optimization cannot erase the bad binding. Also try a missing file.

```powershell
$bad = 'wrong binding.hlsl'
@'
Texture2D<float4> extra : register(t7);

float4 effect(float4 color, float4 parameters) {
    return color * parameters * extra.Load(int3(0, 0, 0));
}
'@ | Set-Content -LiteralPath $bad -Encoding ASCII
$before = (Get-ChildItem build\shaders | Sort-Object Name | Get-FileHash).Hash
foreach ($path in $bad, 'missing-input.hlsl') {
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Effect $path
    if (!$LASTEXITCODE) { throw "Accepted invalid effect $path" }
    $remaining = (Get-ChildItem build\shaders | Sort-Object Name).Name
    $ordinary = @($stages | ForEach-Object { "$_.spv" })
    $ordinary += 'defaults.sha256', 'lighting.sha256', 'filtering.sha256', 'vertex-colors.sha256'
    $ordinary += @(($lighting + $filtering + $colored) | ForEach-Object { "$_.spv" })
    if (Compare-Object $ordinary $remaining) { throw "Wrong files after rejecting $path" }
    powershell.exe -NoProfile -File tools\build-shaders.ps1
    if ($LASTEXITCODE) { throw 'Tint rebuild failed' }
    $after = (Get-ChildItem build\shaders | Sort-Object Name | Get-FileHash).Hash
    if (Compare-Object $before $after) { throw 'Unexpected rebuild hashes' }
}
```

Expect an incompatible binding diagnostic naming the source and
binding 7. The missing file diagnostic must name `missing-input.hlsl`.
Repeat with a used constant buffer at `b2`, a second push constant,
and a function taking `float3` instead of the first `float4`. Expect
a binding, duplicate push constant, or signature error respectively.

Follow the [rectangle checks](rectangles.md) with a complete build first.
To check ordinary drawing after an effect compilation fails, use the
rectangle fixture from that build and the incompatible effect above.

```powershell
$ordinaryPackage = Join-Path $run.FullName 'ordinary-package'
$ordinaryCaptures = Join-Path $run.FullName 'ordinary-captures'
New-Item -ItemType Directory -Path $ordinaryPackage, $ordinaryCaptures -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath 'build\rectangles.exe', 'build\SDL3.dll' -Destination $ordinaryPackage -ErrorAction Stop
$ordinaryLog = Join-Path $run.FullName 'ordinary-shaders.log'
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Effect $bad -OutputDirectory $ordinaryPackage > $ordinaryLog 2>&1
if (!$LASTEXITCODE) { throw 'Expected the incompatible effect build to fail' }
& "$ordinaryPackage\rectangles.exe" $ordinaryCaptures > "$ordinaryCaptures\scene.log" 2>&1
if ($LASTEXITCODE) { throw 'Check ordinary-captures/scene.log' }
```

Expect the same three frames using the remaining ordinary shaders and
`defaults.sha256`. For Direct3D 12, use the fixture built for that backend
and pass `-Backend d3d12` to the shader build.

Then run the [effect checks](effects.md), including the alternate red
and blue channel swap. The same executable must show different colors
with each effect while ordinary draws keep their colors.

Keep the revision, tool versions, commands, output, exit codes, hashes,
and diagnostics in the [local run folder](../README.md#add-a-product-scenario).
Check the remaining rendered pixels with the
[shape](shapes.md), [sprite](sprites.md), [3D camera](camera3.md),
[indexed mesh](mesh.md) and [instancing](instances.md) scenarios.

## Replay older shader packages

[Benchmark replay](benchmark.md#compare-revisions) reads the shader builder
from each source archive to choose the expected files. It normalizes line
endings and matches the builder's SHA-256 against the revisions below.
Any other builder, including an edited copy of one of these, must
supply all nineteen modules and five manifests on each backend.

| Builder revision | SPIR-V manifests | DXIL manifests |
| --- | --- | --- |
| `be67218` | `effects` | `defaults`, `effects` |
| `e6fe86e` and `8e16e60` | `defaults`, `effects` | `defaults`, `effects` |
| `2e5afce` (#67) | `defaults`, `effects`, `lighting` | `defaults`, `effects` |
| `2da82f6` (#82), also used at #70 | `defaults`, `effects`, `lighting`, `filtering` | `defaults`, `effects` |
| `c75667d` (#93) and `f3f2c39` (#106) | `defaults`, `effects`, `lighting`, `filtering` | The same four |

Every revision builds the ordinary and effect modules. `be67218` writes no
`defaults.sha256` for SPIR-V. The [saved builders](../fixtures/package)
cover each row. Run the replay checks from the project root.

```powershell
python -B -m unittest discover -s verification -p test_comparison.py
```

The tests reject each missing or unexpected file for every archived builder.
They also reject altered lighting and filtering files in a saved build.

## Check exact circle edges

Use a Windows desktop with one pixel per logical unit and the
[shape example](../../examples/shapes.jai). In a disposable copy,
change its initial window size to 397 by 245. Use the [shape checks](shapes.md)
to build and run the example. Keep the default zoom.

The middle stop is at (198.5, 154.5). Its outer radius is 16 and its
inner radius is 12. Inspect the client pixels on row 154, counting from
zero. Columns 182 and 214 lie on the outer edge and must show the
background (17, 24, 39). Columns 186 and 210 lie on the inner edge
and must show the route color (45, 212, 191). The odd width exposes
rounding if the shader multiplies by a rounded reciprocal when mapping
pixel centers to logical units. Close the example and retain the capture.
Remove only the disposable copies.
