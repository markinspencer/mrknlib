# Verify the Vulkan rectangle and sprite shader build

Use Windows x64 with the [Vulkan SDK setup](../../README.md#set-up-window-and-graphics-tools).
Only the SDK tools are needed. Start in a disposable copy without a `build`
folder. Repeat the check in a second copy whose path contains a space.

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

- Both vertex shaders take a pair of floats at location 0 and four floats
  at location 1. Trace the color through location 0 between stages to the
  fragment output at location 0.
- The sprite vertex shader also takes two floats at location 2 and four
  at location 3. Check for texel coordinates at location 1 between stages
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
Remove only the disposable copies. Check rendered pixels with the
[rectangle](rectangles.md) and [sprite](sprites.md) scenarios.
