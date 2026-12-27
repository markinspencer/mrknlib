# Shader compiler

Local observations on 2026-12-21

The Windows SDK `dxc` first on PATH listed `-spirv` in help but failed SPIR-V generation. The Vulkan SDK compiler at `$env:VULKAN_SDK\Bin\dxc.exe` compiled the same HLSL shader for both DXIL and SPIR-V.

To recheck, run `Get-Command dxc -All` to see PATH order. Invoke each compiler by its full path on the same HLSL shader with the same entry point and profile. Compile once normally and once with `-spirv`, then check the exit codes and output files.

On 2026-12-23, shader additions exposed stale counts and an invalid output
location in the public recipe. The standalone script rejected project output
under `verification/runs`. Keep project output inside the library under `build/`.
Check the public and test package lists and run
the documented commands from a clean export. The Vulkan inventory contained
15 stages and four manifests, and DXIL contained 11 stages and two manifests.
Use a separate external consumer output path as the standalone scene
recipe specifies. See [the scenario](../verification/scenarios/lighting.md#run-the-standalone-scene).

Recheck the inventories and failure recovery with the
[shader scenario](../verification/scenarios/shaders.md) and the
[package scenario](../verification/scenarios/package.md).

## Take a remainder only of numbers that are not negative

Without the extension `VK_KHR_maintenance8`, Vulkan leaves a signed remainder undefined when either
number is negative. On 2026-12-27 a texture
that repeats showed wrong rows above its top edge on an RTX 2060. [The sampling code](../shaders/sampling.hlsli)
now takes the remainder of the unsigned distance from the edge. Check a wrap or tile
calculation with coordinates below 0, as the [texture sampling fixture](../verification/fixtures/texture_sampling.jai) does.
