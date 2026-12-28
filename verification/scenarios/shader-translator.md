# Verify own shaders in the form for Direct3D 12

This checks how the library turns GLSL into code for Direct3D 12, before any renderer uses it. The
[fixture](../fixtures/shader_translator.jai) needs no window. It draws pictures of 16 by 16 pixels with the debug
layer of Windows and reads them back.

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). The debug layer is part of the optional Windows
feature Graphics Tools. Run this from the project root in PowerShell.

```powershell
$package = "build/shader-translator-$(Get-Date -Format yyyyMMdd-HHmmss)"
New-Item -ItemType Directory $package | Out-Null
jaic verification/fixtures/shader_translator.jai -import_dir modules -exe "$package/shader_translator.exe"
if ($LASTEXITCODE) { throw 'The fixture does not build' }
jaic verification/fixtures/old_shader_translator.jai -shared -exe "$package/old_shader_translator.dll"
if ($LASTEXITCODE) { throw 'The old library does not build' }
Copy-Item "$env:VULKAN_SDK\Bin\shaderc_shared.dll", "$env:VULKAN_SDK\Bin\spirv-cross-c-shared.dll" $package
foreach ($device in 'hardware', 'software') {
    & "$package/shader_translator.exe" $device
    if ($LASTEXITCODE) { throw "The check failed on the $device device" }
}
```

Expect one line per group and `PASS shader translator` twice. The first run draws on the graphics card, the second
one on the software device of Windows. The first mismatch prints `FAIL` and ends the program with code 1. Every
message of the debug layer counts as a mismatch, except the ones about a second output, a depth and a fourth color
part that nobody keeps.

| Group | Expected result |
| --- | --- |
| Names that HLSL knows | A shader with functions called `mul` and `lerp`, uniforms called `saturate`, `frac` and `matrix`, members called `linear`, `point` and `line`, and a parameter with the name of a uniform shows the values set by the program. |
| Nested values | Eleven columns show values from lists of structs inside structs, with a `bool`, `vec2`, `vec3`, `ivec3`, `mat3` and a `float` list, and the start values of a struct. HLSL places many of them at other bytes than Vulkan. |
| Stages that differ | The vertex stage writes a struct, a list and three single outputs. The pixel stage reads three of them. A `flat out` read by a plain `in` runs from 0 to 1, a plain `out` read by a `flat in` stays at 1. |
| Numbers of vertices and copies | A draw starts at vertex 3 and copy 5. The first triangle has `gl_VertexID` 3, the second one 6, and the copies have `gl_InstanceID` 5 and 6, as on Vulkan. |
| Directions | The upper left quarter is drawn at the upper left. `gl_FragCoord` starts at the lower left and `dFdy` counts upwards. |
| NaN and infinity | `isnan`, `isinf` and comparisons find a NaN from a division, a root and a difference. |
| Partly set variables | A shader that sets one element of a list and reads another one loads. The element that nobody set is 0. |
| Refused shaders | `texture()` and `dFdx()` in a loop with a different number of steps for each pixel give the message of the [module](../../modules/mrknlib/shader_translator/messages.jai) with the GLSL file and line. `textureLod()` and `textureGrad()` work there. Writing `color[part]` with a uniform `part` has its own message, in a loop with four steps it works. A function without a `return` is named with its own name. |
| Damaged SPIR-V | No words, three wrong words and the first half of a shader give an error and no code. |
| Libraries | A missing `spirv-cross-c-shared.dll`, another DLL with its name and a version that was never tested each give their own message. Afterwards the right file works again. |
| Memory | Loading, refusing, releasing and unloading keep no memory. |
| Programs of the repository | Every pair of stages in the examples, fixtures and `assets/shaders` that Vulkan takes also works on Direct3D 12 and has the same uniforms, textures and inputs. |

The last line counts what the fixture compared with the reflection of the compiled shaders: the offset of each
uniform, the register of each block, texture and sampler, and the place of each input.

## raylib's files

Give the folder with raylib's GLSL files as a second argument. The
[comparison with raylib](own-shaders.md#compare-with-raylib) shows how to fetch them.

```powershell
& "$package/shader_translator.exe" hardware "$resources/shaders/glsl330"
```

Expect one more line with the number of programs.

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). Afterwards remove only the folder that this run created in `build/`.
