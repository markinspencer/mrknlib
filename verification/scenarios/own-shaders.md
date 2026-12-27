# Verify own shaders on Windows

This checks the calls of the [shader guide](../../modules/mrknlib/shaders.md) in a real
window: what a shader draws, how values and textures reach it, what is refused, and that
raylib's own shader files give raylib's pictures.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/own-shaders/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_LAYER_SYNCVAL_SHADER_ACCESSES_HEURISTIC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/$($run.Name)-$backend"
    & .\tools\build-project.ps1 -Source verification\fixtures\own_shaders.jai -Backend $backend -OutputDirectory $package
    & "$package/own_shaders.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern 'matched$|^PASS|Insert instance layer|VUID|SYNC-HAZARD|Validation Error|D3D12 (ERROR|WARNING)'
}
```

Expect 117 matches on Vulkan, 3 on Direct3D 12, `PASS own shaders`, the line that loads
`VK_LAYER_KHRONOS_validation` on Vulkan and no validation message. The
[fixture](../fixtures/own_shaders.jai) compares every pixel with zero tolerance. It
runs everything three times: at 400 by 200, after a resize to 420 by 240, and at 400
by 200 in a second window. Everything in magenta must stay hidden.

`VK_LAYER_SYNCVAL_SHADER_ACCESSES_HEURISTIC` lets the validation layer look at the textures
that a shader reads. Without it a missing wait before the vertex stage goes unnoticed.

## Pictures

Most of them use a shader that swaps red and blue. RGB (200, 100, 50) becomes (50, 100, 200).

| Picture | Expected result |
| --- | --- |
| `shapes` | Rectangles, textures, mirrored parts, thin and thick lines and outlines inside the shader are swapped, those outside are not. `clear_background` keeps its color. Circles, gradients and text are checked at nine points. |
| `unusable-numbers` | Only the background. The calls with NaN and infinite numbers of the [shapes texture check](drawing-modes.md#shapes-texture) succeed inside a shader too, with and without a shapes texture. In a 3D view the circles name the missing `end_mode_3d`. |
| `values`, `kept-values` | 19 squares show one value each: `float`, `vec2`, `vec3`, `vec4`, `ivec3`, `uint`, `bool`, three elements of a `vec3` list, a `float` list, a struct in a list, a moved point through a `mat4`, and start values from the text. A value set between two squares changes only the later one. In the next frame all of them are still there. |
| `start-values` | Five squares show start values: a struct, a list of structs, a struct with a matrix and a list inside, one that only the vertex stage has, and `0.0` in one stage with `-0.0` in the other. |
| `numbers-of-another-kind` | After a refused `s32` for a `uint`, `u32` for an `ivec2` and whole numbers for a `vec3` the squares still show the last values. A `bool` takes `s32` and `u32`. A list of `Vector2` for a `vec3` list and of `Vector4` for a `float` list are refused, plain numbers and `Vector3` are taken. |
| `older-versions` | Texts for `#version 140`, `150` and `310 es` with `bool`, `uint` and a start value show the right colors. A vertex stage with `gl_VertexIndex` loads with a warning, and its start value is 0. |
| `many-values` | 5,000 squares with a value of their own in one frame. |
| `wrap` | Texture coordinates from -1 to 2 with `.REPEAT`, `.CLAMP` and `.MIRROR_REPEAT`. |
| `window-coordinates`, `target-coordinates`, `steps` | `gl_FragCoord` starts at the lower left in the window and in a render texture. `dFdy` counts upwards. |
| `shape-coordinates` | `fragTexCoord` in four steps for each axis. Red grows to the right and green downwards across the whole rectangle, gradient, `draw_pixel` and rounded rectangle without roundness. They turn with the turned rectangle. A triangle has them from corner to corner. In a circle sector and in an outline each piece starts again. Two lines drawn as turned rectangles have them from end to end. The fixture also reads ten lines and outlines from the window, which must have `(0, 0)` everywhere. |
| `second-textures`, `kept-second-texture`, `second-target` | The right half shows a second texture, changed four times in one frame, updated and unloaded while drawings wait. It stays set in the next frame. A render texture works after something was drawn into it. |
| `released` | A square whose shader was unloaded right after the drawing still shows. |
| `vertex-stage`, `vertex-stage-texture` | Outputs and inputs in different orders join by name. A uniform moves the corners. A vertex stage reads the color of a render texture that changed in the same frame. |
| `moved-lines` | The vertex stage moves everything 200 pixels to the right. Rectangles, thin, thick and dashed lines and a line strip from x = -180 to -80 and from -60 to 60 appear complete. |
| `shapes-3d`, `normal-x`, `normal-y`, `normal-z` | Triangles, a cube and a line in a 3D view with four shaders, in the window and in a render texture. Depth, `gl_FragDepth`, the separate matrices and the direction of each side are right. |
| `billboards` | Four billboards take the active shader, with the texture, a mirrored one with a tint, a part of the texture and the direction towards the viewer. The nearer one hides the one behind it. The last one is drawn after `end_shader_mode` and keeps its colors. |
| `scopes` | A clip, a 2D camera, additive blending and alpha inside a shader. |
| `nested`, `suspended`, `after-discarded`, `after-canceled` | A second begin switches the shader. A render texture starts without one. A frame with a missing end is not shown, and the next one is right. |
| `target-read-in-frame` | Reading a render texture in the middle of a frame leaves the drawings before and after it alone. |
| `unused-names`, `memory` | Names that a shader does not use cause no error. A uniform may be called `sampler`. Loading and unloading keeps no memory. |
| `other-ways` | A text with a byte order mark, `texture2D` with two and three arguments, `gl_FragColor`, a second output that is never written, an `#extension` inside an unused `#ifdef` and a comment that starts on the line of `#version` and ends later work as in raylib. |

The fixture also compares the text of each refusal, for example the file name and the line of a
mistake, locations of other shaders, wrong types, uniforms that differ between the stages and textures of
other kinds. A name that the picture does not depend on has the location -1.

On Direct3D 12 every call returns the common error and the normal drawing goes on.

## Programs without own shaders

This program shows the name `shaderc_shared.dll` as a text and loads no shader. Its packages must not have the
compiler. The Direct3D 12 package of the fixture must not have it either.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    & .\tools\build-project.ps1 -Source verification\fixtures\names_shader_compiler.jai -Backend $backend -OutputDirectory "build/$($run.Name)-names-$backend"
}
Get-ChildItem "build/$($run.Name)-*/shaderc_shared.dll" | ForEach-Object { $_.Directory.Name }
```

Expect one line, the Vulkan package of the fixture.

## A missing compiler

Copy the Vulkan package twice. Delete `shaderc_shared.dll` in the first copy. In the second one replace
the text `MSVCP140.dll` inside the DLL with the name of a file that does not exist, for example
`MSVCP14X.dll`. This stands for a computer without the Visual C++ runtime.

```powershell
foreach ($case in 'missing', 'runtime') {
    $copy = "build/$($run.Name)-$case"
    Copy-Item -Recurse "build/$($run.Name)-vulkan" $copy
    $library = (Resolve-Path "$copy/shaderc_shared.dll").Path
    if ($case -eq 'missing') { [IO.File]::Delete($library) }
    else {
        $latin = [Text.Encoding]::GetEncoding(28591)
        [IO.File]::WriteAllBytes($library, $latin.GetBytes($latin.GetString([IO.File]::ReadAllBytes($library)).Replace('MSVCP140.dll', 'MSVCP14X.dll')))
    }
    $output = New-Item -ItemType Directory "$run/$case"
    & "$copy/own_shaders.exe" $output.FullName $case
    if ($LASTEXITCODE) { throw "The case $case failed" }
}
```

Expect `PASS without the compiler` twice, first after `Own shaders need shaderc_shared.dll beside the program.` and
then after `shaderc_shared.dll needs the Microsoft Visual C++ runtime for x64`. The program goes on and draws a frame.

## Compare with raylib

[These scenes](../fixtures/raylib_shaders/scenes.jai) follow raylib's examples for textures, post-processing,
palettes, spotlights, rounded rectangles, raymarching and 3D shapes. One program draws them with raylib, the other one
with mrknlib. Both read raylib's unchanged files. The examples have the
[zlib license](https://github.com/raysan5/raylib/blob/6.2/LICENSE). Their files are not in this repository, because
[some of the pictures](https://github.com/raysan5/raylib/blob/6.2/examples/shaders/resources/LICENSE.md) have no free license.

```powershell
$source = New-Item -ItemType Directory "$run/source"
Invoke-WebRequest https://github.com/raysan5/raylib/archive/refs/tags/6.2.zip -OutFile "$source/raylib.zip"
Expand-Archive "$source/raylib.zip" $source
$resources = "$source/raylib-6.2/examples/shaders/resources"
$pictures = New-Item -ItemType Directory "$run/raylib"
$package = "build/$($run.Name)-vulkan"
jaic verification/fixtures/raylib_shaders/original.jai -exe "$package/original.exe"
if ($LASTEXITCODE) { throw 'The raylib program does not build' }
jaic verification/fixtures/raylib_shaders/main.jai -import_dir modules -exe "$package/compared.exe"
if ($LASTEXITCODE) { throw 'The mrknlib program does not build' }
& "$package/original.exe" $resources $pictures.FullName
if ($LASTEXITCODE) { throw 'raylib could not draw its pictures' }
& "$package/compared.exe" $resources $pictures.FullName > "$run/compared.log" 2>&1
if ($LASTEXITCODE) { throw "Check $run/compared.log" }
Select-String -LiteralPath "$run/compared.log" -Pattern 'differ|^PASS|VUID|SYNC-HAZARD|Validation Error'
```

Expect `PASS raylib's shaders` after 22 pictures of 800 by 450. On the NVIDIA RTX 2060 20 of them were identical.
`raymarching` had one pixel with a difference of 3, and `bloom` 174 of up to 17 at the edges of the shapes, because it reads
between two pixels. The check allows 16 pixels for each picture and 1,000 for `bloom`. For the post-processing raylib
first turns its render texture around, so that both store it from the top.

## Run the example

Build the [effects example](../../examples/effects.jai) as in the [README](../../README.md#apply-a-color-effect).
At 480 by 200, check the disk centers at (88, 100), (240, 100) and (392, 100). Expect (240, 168, 96), (240, 84, 24) and
(240, 168, 96). Press **Space** to change only the middle disk to (60, 168, 96). Enlarge the window, minimize it,
restore it and press **Space** again.

## Seeded mistakes

Each of these changes made the check fail with the message on the right.

| Change | Message |
| --- | --- |
| Store a list of `vec3` without gaps | `values` pixel (160, 10) |
| Pass a matrix by rows | `values` pixel (240, 10) |
| Let a value change earlier drawings | `values` pixel (20, 10) |
| Ignore start values | `values` pixel (260, 10) |
| Write a value into one stage only | `values` pixel (0, 10) |
| Leave `gl_FragCoord` at the top left | `window-coordinates` pixel (0, 0) |
| Join the stages by order | `vertex-stage` |
| Use one normal for all sides | `normal-x` pixel (190, 90) |
| Do not keep a texture for waiting drawings | `Renderer reset before presentation. Recreate the textures.` |
| Do not keep a shader for waiting drawings | `Renderer reset before presentation. Load the shaders again.` |
| Reuse location numbers in the next shader | `This location belongs to another shader.` |
| Count lines of the prepared text | `fs_code:7` in place of `fs_code:6` |
| Do not wait before the vertex stage | `SYNC-HAZARD-READ-AFTER-WRITE` |
| Cut thin, thick or dashed lines or a line strip before the vertex stage | `moved-lines` pixels (20, 10), (20, 18), (20, 30) and (20, 40) |
| Ignore start values inside structs | `This uniform is a uint. Pass one u32.`, because the second pass also finds each `bool` |
| Take an `s32` for a `uint`, whole numbers for a `vec3` or `Vector2` for a `vec3` list | `expected the error ... got true` |
| Accept other types or start values in the two stages | `a refused shader is empty` |
| Compare start values by their bits | `The uniform 'zero' has different start values in the two stages.` |
| Refuse a text whose start values cannot be read | The reason in place of the shader |
| Load it without a word | `warn about unread start values` |
| End a comment with the line of `#version` | `no matching overloaded function found` |
| Count names that only an unread output, another element or a whole struct touches | `inputs that only an unread output needs are -1` or `the shader does not use ...` |
| Let `texture2D` take only two arguments | `Too many args in macro texture2D` |
| Draw billboards without the shader | `billboards` pixel (0, 0) |
| Look for the name of the DLL in the program | Four packages with the compiler in place of one |
| Keep the memory of the values | `4 arrays with 3072 bytes were never released` |
