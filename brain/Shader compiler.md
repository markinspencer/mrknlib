# Shader compiler

Local observations on 2026-12-21

The Windows SDK `dxc` first on PATH listed `-spirv` in help but failed SPIR-V generation. The Vulkan SDK compiler at `$env:VULKAN_SDK\Bin\dxc.exe` compiled the same HLSL shader for both DXIL and SPIR-V.

To recheck, run `Get-Command dxc -All` to see PATH order. Invoke each compiler by its full path on the same HLSL shader with the same entry point and profile. Compile once normally and once with `-spirv`, then check the exit codes and output files.
