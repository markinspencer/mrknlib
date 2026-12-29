# Build the shader compiler again

`load_shader` uses two DLLs that come with the library. [One script](../../tools/build-shader-compiler.ps1) builds both
from public sources. Run this to check the files in the repository, or after changing a version or an option in the script.

| File | Bytes | SHA-256 |
| --- | --- | --- |
| [shaderc_shared.dll](../../modules/mrknlib/shader_compiler/shaderc_shared.dll) | 5,310,464 | `d56ee797f85dc120981acf64a48ea16559d77324861368ea64c7eca49ab56939` |
| [spirv-cross-c-shared.dll](../../modules/mrknlib/shader_translator/spirv-cross-c-shared.dll) | 1,518,592 | `0aa18e19c92ded736384c2048eba7cd9bcb1b0b434b55fa768a69346f851e173` |

The sources are those of the Vulkan SDK 1.4.370.0. Its [list of parts](https://vulkan.lunarg.com/sdk/config/1.4.370.0/windows/config.json)
names a commit of shaderc's [known-good](https://github.com/google/shaderc/blob/c4c0e3283f08a6b5706c8dc4372fbab2c20092eb/known_good.json)
list and a tag of SPIRV-Cross. The script fetches these commits:

| Project | Commit |
| --- | --- |
| [shaderc](https://github.com/google/shaderc) v2026.5 | `a990be083b48bd2357fe0c2db553ca92ac125494` |
| [glslang](https://github.com/KhronosGroup/glslang) | `d1af4663be4afac702c852479b233a93272165b9` |
| [SPIRV-Tools](https://github.com/KhronosGroup/SPIRV-Tools) | `bae21b0eccf2959ae63addd37723403a30eb1070` |
| [SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) | `fb1379425b16e58dcbdda7be0f8604a7f5cdce78` |
| [SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross), API 0.70.0 | `9386697ee5848b5244ebd39009568822a9d915bb` |

Two things differ from the files of the SDK. The Microsoft Visual C++ runtime is linked into the DLLs. The parts that the library never
calls are left out: HLSL as input of shaderc, and Metal, C++ and JSON as output of SPIRV-Cross.

## Build

Use a PowerShell session with the [MSVC tools](../../README.md#build-the-standalone-consumer), Git, Python,
[CMake 4.5.2](https://github.com/Kitware/CMake/releases/tag/v4.5.2) and [Ninja 1.13.2](https://github.com/ninja-build/ninja/releases/tag/v1.13.2)
in the search path. The files above come from MSVC 14.44.35207 with the Windows SDK 10.0.26100.0. Another version of the
compiler gives other bytes. The build needs about 650 MB in the folder that you name. The folder can have any path.

```powershell
.\tools\build-shader-compiler.ps1 -WorkDirectory build\shader-compiler
```

The last lines show the two checksums. Expect those of the table. After a change, copy the new files and update the table.

```powershell
Copy-Item build\shader-compiler\shaderc\libshaderc\shaderc_shared.dll modules\mrknlib\shader_compiler
Copy-Item build\shader-compiler\spirv-cross\spirv-cross-c-shared.dll modules\mrknlib\shader_translator
dumpbin /dependents modules\mrknlib\shader_compiler\shaderc_shared.dll modules\mrknlib\shader_translator\spirv-cross-c-shared.dll
```

Expect `KERNEL32.dll` as the only name for each file. Then run the [shader translator](shader-translator.md),
[own shader](own-shaders.md) and [package](package.md) checks with raylib's files.

## License files

Each DLL has a license file beside it. The first sections hold the license texts of its projects, unchanged. Update them and the commits
at the top by hand. The last section has the copyright notices of all source files that go into the DLL, with their license, because the texts of
the projects leave out most names. [Another script](../../tools/shader-compiler-notices.py) writes it again from the finished build. It asks Ninja
for every compiled and included file.

```powershell
python tools\shader-compiler-notices.py build\shader-compiler\shaderc shaderc_shared modules\mrknlib\shader_compiler\shaderc-LICENSE.txt
python tools\shader-compiler-notices.py build\shader-compiler\spirv-cross spirv-cross-c-shared modules\mrknlib\shader_translator\spirv-cross-LICENSE.txt
git diff --stat modules
```

For the commits above, expect no difference.

## Compared with the files of the SDK

| | SDK 1.4.370.0 | This build |
| --- | --- | --- |
| Needs | `MSVCP140.dll`, `VCRUNTIME140.dll`, `VCRUNTIME140_1.dll` and Windows | `KERNEL32.dll` |
| `shaderc_shared.dll` | 5,284,280 bytes | 5,310,464 bytes |
| `spirv-cross-c-shared.dll` | 2,290,616 bytes | 1,518,592 bytes |
| First shader of a program, GLSL to SPIR-V | 24.0 ms | 24.1 ms |
| One of raylib's fragment shaders after that, GLSL to SPIR-V | 0.65 ms | 0.65 ms |
| The same shader, SPIR-V to HLSL | 0.25 ms | 0.24 ms |

The times are medians of 49 shaders and 12 runs for each build in turns, on Windows 11 on 2026-12-29.

On the same day both builds got the 63 files in raylib's `glsl330` folder and the four files in `assets/shaders`, whole and with 12 random
mistakes in each. All 5,226 results of shaderc and 687 of SPIRV-Cross were the same: the SPIR-V, the HLSL and every message.

A debugger listed each file that the [package with an own shader](../fixtures/package_own_shader.jai) loads, up to 97 on Vulkan and 76 on Direct3D 12.
None belongs to the Visual C++ runtime, also none of the graphics driver. The computer had that runtime installed.
A run on a computer without it is still missing.
