# Verify the Vulkan rectangle shader build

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

Expect exit code `0`, the selected DXC path and version, and two validated
modules. Check the printed inputs, entry points, and profiles against the
[shader interface](../../shaders/README.md).

```powershell
spirv-val.exe --target-env vulkan1.0 build\shaders\rectangle.vert.spv
$LASTEXITCODE
spirv-val.exe --target-env vulkan1.0 build\shaders\rectangle.frag.spv
$LASTEXITCODE
spirv-dis.exe build\shaders\rectangle.vert.spv
spirv-dis.exe build\shaders\rectangle.frag.spv
Get-FileHash build\shaders\*.spv
```

Both validators must exit `0`. Check the disassembly for `main` in the
correct stage. The vertex inputs are a pair of floats at location 0 and
four floats at location 1. Trace the color through location 0 between
stages to the fragment output at location 0. Compare the module hashes
across copies built with the same compiler and options.

If both SDK compilers are available, open a separate PowerShell session.
Keep both SDKs on `PATH` with the Windows SDK first. Run the build again
with `$env:VULKAN_SDK = $null` in that session. The Windows SDK DXC
1.8.2502.11 fails the SPIR-V probe. Expect the build to skip it, select
the Vulkan SDK DXC 1.10.0.5607, and validate both modules. Close that session.

## Reject a broken rebuild

In a disposable copy that just passed, keep both modules in place.
Replace only the fragment shader with a reference to an undefined color.

```powershell
$broken = 'float4 main() : SV_Target0 { return missing_color; }'
Set-Content -LiteralPath shaders\rectangle.frag.hlsl -Value $broken -Encoding ASCII
powershell.exe -NoProfile -File tools\build-shaders.ps1
$LASTEXITCODE
Test-Path -LiteralPath build\shaders\rectangle.vert.spv
Test-Path -LiteralPath build\shaders\rectangle.frag.spv
```

Expect a nonzero exit code. The error must identify the fragment stage,
`rectangle.frag.hlsl`, and the location of `missing_color` on line 1.
Both path checks must return `False`. Restore the original source from the
clean checkout. Rebuild and verify that both modules pass validation again.

Keep the revision, tool versions, commands, output, exit codes, hashes,
and diagnostics in the [local run folder](../README.md#add-a-product-scenario).
Remove only the disposable copies. This check covers shader compilation.
Verify pixels separately with the renderer.
