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
the SDL folder. Vulkan uses `shaders` and Direct3D 12 uses `dxil`. Each folder contains exactly nineteen modules
and five manifests, `defaults.sha256`, `effects.sha256`, `lighting.sha256`,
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
compiler. Both packages hold `shaderc_shared.dll` from the SDK and `shaderc-LICENSE.txt`. The one for
Direct3D 12 also holds `spirv-cross-c-shared.dll` and `spirv-cross-LICENSE.txt`. The other packages hold
none of them. The program draws the left half of its window through the shader, which swaps red and blue.
The check takes away one DLL at a time. The program must then report
`Own shaders need shaderc_shared.dll beside the program.` or
`Own shaders on Direct3D 12 need spirv-cross-c-shared.dll beside the program.`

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
