# Verify the Vulkan shape and sprite shader build

Use Windows x64 with the [Vulkan SDK setup](../../README.md#set-up-window-and-graphics-tools).
The build checks need only the SDK tools. Start in a disposable copy
without a `build` folder. Repeat in a second copy whose path contains
a space. The final pixel check also requires the
[Windows build tools](../../README.md#build-the-standalone-consumer)
and a connected desktop.

## Check the compiler and modules

Run these commands in PowerShell from each copy's root.

```powershell
Get-Command dxc.exe -All
powershell.exe -NoProfile -File tools\build-shaders.ps1
$LASTEXITCODE
```

Expect exit code `0`, the selected DXC path and version, and four validated
modules. Check the printed inputs, entry points, and profiles against the
[shader interface](../../shaders/README.md).

```powershell
$stages = 'rectangle.vert', 'rectangle.frag', 'sprite.vert', 'sprite.frag'
foreach ($stage in $stages) {
    $module = "build\shaders\$stage.spv"
    spirv-val.exe --target-env vulkan1.0 $module
    if ($LASTEXITCODE) { throw "Invalid $module" }
    spirv-dis.exe $module
    if ($LASTEXITCODE) { throw "Cannot disassemble $module" }
}
Get-FileHash build\shaders\*.spv
```

Each validation must exit `0`. Compare the module hashes across copies
built with the same compiler and options. Check each disassembly for
`main` in the correct stage.

- Both vertex shaders take two floats at locations 0 and 2 and four
  floats at locations 1 and 3. Trace the color through location 0
  between stages to the fragment output at location 0.
- Check the `rectangle` vertex shader for unsigned specialization
  constants 0 and 1. These supply the drawable dimensions. Verify that
  locations 1 and 2 between stages carry flat values. In the fragment
  shader, trace `FragCoord` through the distance check. Expect a discard
  path for samples inside the hole or outside the circle.
- Check the sprite shaders for texel coordinates at location 1 between stages
  and flat bounds at location 2. The sprite fragment shader must read
  set 0, binding 0, fetch a single texel inside the bounds at mip level
  0, and multiply its RGBA channels by the vertex tint.

If both SDK compilers are available, open a separate PowerShell session.
Keep both SDKs on `PATH` with the Windows SDK first. Run the build again
with `$env:VULKAN_SDK = $null` in that session. The Windows SDK DXC
1.8.2502.11 fails the SPIR-V probe. Expect the build to skip it, select
the Vulkan SDK DXC 1.10.0.5607, and validate all four modules. Close that session.

## Reject a broken rebuild

In a disposable copy that just passed, keep all four modules in place.
Break the rectangle fragment shader, then repeat with the sprite fragment
shader. The second failure checks that a late error leaves no partial build.

```powershell
$broken = 'float4 main() : SV_Target0 { return missing_color; }'
foreach ($stage in 'rectangle.frag', 'sprite.frag') {
    $source = (Resolve-Path "shaders\$stage.hlsl").Path
    $original = [IO.File]::ReadAllBytes($source)
    try {
        Set-Content -LiteralPath $source -Value $broken -Encoding ASCII
        powershell.exe -NoProfile -File tools\build-shaders.ps1
        if (!$LASTEXITCODE) { throw "Accepted invalid $source" }
        if (Get-ChildItem build\shaders\*.spv*) { throw 'Found stale shader output' }
    } finally {
        [IO.File]::WriteAllBytes($source, $original)
    }
    powershell.exe -NoProfile -File tools\build-shaders.ps1
    if ($LASTEXITCODE) { throw "Rebuild failed after restoring $source" }
    Get-FileHash build\shaders\*.spv
}
```

Each failed build must exit nonzero. Check that the diagnostic names
the fragment stage, the changed file and `missing_color` on line 1.
Expect no `.spv` or temporary modules after a failure. Each successful
retry must restore all four hashes.

Keep the revision, tool versions, commands, output, exit codes, hashes,
and diagnostics in the [local run folder](../README.md#add-a-product-scenario).
Check rendered pixels with the
[rectangle](rectangles.md), [shape](shapes.md), and [sprite](sprites.md) scenarios.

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
