# Check a relocatable Jai package on Windows

Use Windows x64 at 100% display scale. Finish the [Jacket, MSVC and graphics
setup](../../README.md#set-up-window-and-graphics-tools) for both backends.
Run from the library root with Python 3.12 or newer and a desktop reserved
for the check.

```powershell
python verification/package.py --out "verification/runs/package-$(Get-Date -Format yyyyMMdd-HHmmss)"
```

The script exports a disposable library with inherited write-denial rules.
It builds [one caller](../fixtures/package.jai) from a separate directory
with spaces. Vulkan uses its default `build` output. Direct3D 12 uses an
explicit output path and asset source. The Direct3D 12 source includes a
second image in a subdirectory. The check compares each package's complete
asset inventory and file contents with its selected source. Each package
also receives the matching shader folder. It receives `SDL3.dll` only if
the program imports it, which is the case when `JAIC_NATIVE_LIBS` points to
the SDL folder. Vulkan uses `shaders` and Direct3D 12 uses `dxil`. Each folder contains exactly sixteen modules
and four manifests, `defaults.sha256`, `effects.sha256`,
`filtering.sha256` and `vertex-colors.sha256`. The check recomputes every manifest from its modules
in the [documented order](../../shaders/README.md#package-files). It also runs
`tools/build-shaders.ps1` on its own from `Unrelated Launch` and applies
the same inventory check to that output.
Check the logs in `evidence` and the runtime files in `Moved Packages`.
Use `--build-only` for an isolated build check that skips the windows and captures.

It also builds [a program that never opens a window](../fixtures/package_without_window.jai)
on both backends. That package holds the program, the build marker and, if Jacket
has FreeType, its notice. It has no SDL and no shaders. The program runs and prints
the red pixel `{230, 41, 55, 255}`.

[A program with its own shader](../fixtures/package_own_shader.jai) checks the shader
compiler. Both packages hold `shaderc_shared.dll` and `shaderc-LICENSE.txt`. The one for
Direct3D 12 also holds `spirv-cross-c-shared.dll` and `spirv-cross-LICENSE.txt`. The other packages hold
none of them. The program draws the left half of its window through the shader, which swaps red and blue.
The check takes away one DLL at a time. The program must then report
`Own shaders need shaderc_shared.dll beside the program.` or
`Own shaders on Direct3D 12 need spirv-cross-c-shared.dll beside the program.`

No program and no DLL in any of these packages may import a file of the Microsoft Visual C++ runtime, such as
`vcruntime140.dll` or `msvcp140.dll`. The check asks `dumpbin /dependents`, which lists the files that load at the start and
the ones that load on their first call. It cannot see a DLL that a program loads by name while it runs.
The C library of Windows, `ucrtbase.dll` and the names that begin with `api-ms-win-crt`, is allowed.

The program without a window builds again as `Space [x64].jai`, because PowerShell reads brackets as a pattern. It must do without
the runtime under this name too. With `-KeepRuntime` it must import the runtime, and the build script must name the files.

[A program without a window](../fixtures/package_native_library.jai) links small libraries of its own. Each one prints a
line and returns 37. The check compiles them with `cl.exe`. Each program must work, and the build script must name every
runtime file that the program imports.

| Library | Built with | Runtime files |
| --- | --- | --- |
| [A C library](../fixtures/package_c_library.c) that uses the C runtime | `/MD` and `/MT` | None |
| [A C++ library](../fixtures/package_cpp_library.cpp) that keeps an exception and throws it again | `/MD` | At least one |
| The same C++ library | `/MT` | Allowed |
| [A C library with its own `memcpy`](../fixtures/package_own_memcpy.c) | `/MD` | Allowed |
| [A C++ library](../fixtures/package_exception_library.cpp) whose exception [a DLL](../fixtures/package_exception_dll.cpp) sees | `/MD` | Allowed |

[A program with its own build code](../fixtures/package_build_code.jai) adds a text to the end of the finished program.
The package must keep it.

### How the runtime leaves a program

`jaic` runs once and links the program as always. This program is the package, unless [a second link](../../tools/package-runtime.ps1)
of the same object files is safe. The script takes the second program only if all of this is true:

- The first one imports only `VCRUNTIME140.dll` of the runtime, and from it only functions that the start code and plain C code
  use, such as `memcpy`. A program with C++ exceptions imports others.
- Every other import is `SDL3.dll`, the C library of Windows or a name on the script's short list, such as `kernel32.dll`. A file with
  a listed name in the package folder keeps the first program. Any other DLL may share the runtime with the program.
- `LINK` and `_LINK_` are empty, and `jaic` uses Microsoft's linker.
- Repeating the first link gives the same program, apart from its time stamps and hashes. This finds linker settings of the
  game's build code that change the program, and later changes to the file. It cannot find settings that only write another file.
- The second link succeeds, and its program imports no file of the runtime.

If anything else is the case or a step fails, the first program stays. The last line of the script then names the runtime files it needs.

`-KeepRuntime` always keeps the first program. Use it in these two cases, which the script cannot see:

- The build code of the game writes a map or notes something else about the finished program, such as a hash. Without the switch
  these describe the first program and not the one in the package.
- The game loads C++ DLLs by name while it runs. Without the switch, a handler that such a DLL gave to `std::set_terminate` cannot
  ask for the exception that ends the game.

A Vulkan build that cannot find `vulkan.lib` says that `VULKAN_SDK` has to be set. The
[build script test](../test_build_project.py) checks this with a stand-in for the compiler
and belongs to the [Python tests](../README.md#check-the-task-board).

Both executables run from `Unrelated Launch`, which has competing shader
folders and images. The fixture checks the reported renderer and all
18,432 client pixels. It expects a peach rectangle, a blue rectangle from
the [custom HLSL](../fixtures/package_effect.hlsl), and a green packaged image
on a dark background. Passing an explicit relative image path changes
the sprite to purple while leaving the other pixels unchanged.

The same command checks the following recovery cases on each renderer.

| Change | Expected result |
| --- | --- |
| Remove the package's rectangle vertex shader. | Frame rejection names the backend and missing file. |
| Replace a packaged fragment with the other backend's output. | Frame rejection names the backend and invalid shader format. |
| Replace the custom effect fragment with the valid default tint. | Frame rejection names the effect and its mismatched manifest. |
| Remove the packaged image. | Loading reports the intended package path and leaves the working directory intact. |
| Rebuild after making the custom HLSL invalid. | The build names the backend and source, exits unsuccessfully and leaves no stale executable. Restoring the source and rebuilding succeeds. |
| Add an unrelated directory within the existing shader output. | The package builder rejects the collision and preserves the directory. |

Check the final restored frame against the same pixel expectations.
Follow the [first-use guide](first-use.md) for the interactive pointer and
3D scene applications. Use the [filtering scenario](filtering.md) to verify
missing and restored smooth shader files in packages for both renderers.
