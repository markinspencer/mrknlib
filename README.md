# mrknlib

mrknlib is a Jai library for Windows x64. Use the [public module](modules/mrknlib/README.md)
to open a window, handle input, draw 2D and 3D scenes, and play sounds and music.
Start with the [first program](modules/mrknlib/README.md#your-first-program), or
[build a terminal program](#build-the-standalone-consumer) without graphics tools.

Get the library with `git clone https://github.com/markinspencer/mrknlib.git`, or download
it as a ZIP file from that page and unpack it.

## Draw your first frame

The calls have the names and the shape of raylib's. Copy the
[first program](modules/mrknlib/README.md#your-first-program) from the module guide,
build it with one command and change it. The guide goes on with input, shapes, text,
pictures, sound and a camera.

The [introductory project](examples/external/loop/main.jai) shows a second loop with
`draw_frame`. It reads events, runs your block and shows the result, and throws the
picture away if the block leaves early. [Other frame loops](modules/mrknlib/frames.md)

Build [Signal Ridge](examples/external/ridge/README.md) for a complete
external 3D project with a lit model, instancing, camera controls and
a measured overlay. It runs on either renderer.

## Build a relocatable Jai project

Prepare [Jacket and MSVC](#build-the-standalone-consumer) through
`jaic --version`, then set up [SDL3 and your renderer](#set-up-window-and-graphics-tools)
in that PowerShell session. For a read-only checkout, use only the environment
setup steps in those sections.

In the same configured session, change to a separate project folder outside
the library checkout. Use the [pointer source](examples/external/pointer/main.jai)
as `main.jai`. Set `$library` to the absolute path of the mrknlib checkout.

```powershell
& "$library\tools\build-project.ps1" -Source .\main.jai
```

Launch `build\main.exe` by its path from any working directory. The package
holds the program and a copy of your `assets` folder if present. It also holds
what the program needs: the selected renderer's shaders if
it draws, `SDL3.dll` if it imports SDL, and the shader compiler with its licenses if it
[loads its own shaders](modules/mrknlib/shaders.md#give-your-program-to-others). If Jacket has FreeType, its notice is
there too. The small file `.mrknlib-project` lists what the script has put there, so that the next build can replace it. Move the whole `build` directory to move the package. The library
checkout can be read-only.

### What the other computer needs

`tools\build-project.ps1` leaves the Microsoft Visual C++ runtime out of your game where it can prove that this is safe.
If the game still needs the runtime, the last line of the script names the files. Give others Microsoft's installer
[vc_redist.x64.exe](https://aka.ms/vs/17/release/vc_redist.x64.exe) with such a game. Without that line there is
nothing to install. A game built for Vulkan also needs a graphics driver with Vulkan.

Expect the line with a C++ library, a DLL of your own or your own linker settings. The script looks only at the program.
It cannot know what the DLLs beside it need.

Add `-KeepRuntime` to leave the program as `jaic` linked it, with the runtime. Do so if your build code writes a map or
notes something else about the finished program, or if the game loads C++ DLLs by name while it runs.

If you build with `jaic` yourself, every program needs `vcruntime140.dll` of that runtime, so give others the installer.
These arguments avoid the file, but they are safe only in a program without C++ libraries and without DLLs of its own:

```powershell
jaic main.jai -import_dir "$library\modules" -link_arg libcmt.lib -link_arg libvcruntime.lib -link_arg ucrt.lib -link_arg vcruntime.lib -link_arg /NODEFAULTLIB:libucrt.lib
```

To select Direct3D 12 and build into a custom output folder with a custom effect,
pass the supplied HLSL file to the build command.

```powershell
& "$library\tools\build-project.ps1" -Source .\main.jai -Backend d3d12 -OutputDirectory '.\Direct3D package' -Effect "$library\verification\fixtures\package_effect.hlsl"
```

To build your own effect, pass its HLSL file to `-Effect`.

Relative inputs and the output option are relative to the build command's
working directory. Use `-Assets` to copy a different directory into the package
as `assets`. Choose one output directory per package you want to keep. Edit the
project's sources and assets before rebuilding. The builder removes the old
executable before compilation and publishes the replacement after the rest of
the package succeeds. Choose an output without conflicting files for the first
build.

To package sample files, copy them into your project's `assets` folder before
building. This example copies [alpha.png](assets/images/alpha.png),
[patches.jpg](assets/images/patches.jpg) and
[NotoSans-Regular.ttf](assets/fonts/noto-sans/NotoSans-Regular.ttf), plus the font license.

```powershell
New-Item -ItemType Directory -Force -Path .\assets/images, .\assets/noto-sans | Out-Null
Copy-Item -LiteralPath "$library/assets/images/alpha.png", "$library/assets/images/patches.jpg" -Destination .\assets/images
Copy-Item -LiteralPath "$library/assets/fonts/noto-sans/NotoSans-Regular.ttf", "$library/assets/fonts/noto-sans/OFL.txt" -Destination .\assets/noto-sans
& "$library/tools/build-project.ps1" -Source .\main.jai
```

Use `package_asset_path("images/alpha.png")` for the packaged image,
`"images/patches.jpg"` for the JPEG and `"noto-sans/NotoSans-Regular.ttf"`
for the font. The helper adds the `assets` directory. Check its diagnostic
before loading the returned path. The [sample image notice](assets/images/README.md)
describes the generated images. The [font license](assets/fonts/noto-sans/OFL.txt)
travels with the font. The [TrueType example](examples/external/truetype/main.jai)
loads the font from this location and draws a label.

In the [pointer source](examples/external/pointer/main.jai), insert these lines
in `show` immediately after `defer m.close_window();`. The window is open
at this point and the existing `m` import is in scope.

```jai
    path, path_error := m.package_asset_path("images/alpha.png");
    if path_error return path_error;
    texture, load_error := m.load_texture(path);
    if load_error return load_error;
    defer m.unload_texture(texture);
```

The diagnostics return from `show` to the existing caller. The texture is
unloaded before the window closes. The pointer stays visually unchanged
because loading a texture alone draws nothing.

The [first-use guide](verification/scenarios/first-use.md) adds a sprite and a
small 3D scene. The [package check](verification/scenarios/package.md) verifies
both renderers, relocation and recovery.

## Select a Windows renderer

Vulkan is the default. The drawing examples, including
[sound](#play-a-sound-while-drawing), use the same Jai source on both renderers.
For an explicit selection, append these options to the commands below.

| Renderer | Shader build | `jaic` build | Runtime shader folder |
| --- | --- | --- | --- |
| [Vulkan](modules/mrknlib/renderers.md#vulkan) | `-Backend vulkan` | `- mrkn_backend=vulkan` | `build\shaders` |
| [Direct3D 12](modules/mrknlib/renderers.md#direct3d-12) | `-Backend d3d12` | `- mrkn_backend=d3d12` | `build\dxil` |

Use each option once. The commands below put the executable and its shader
folder under `build`. Repository examples that open relative asset paths use
the repository root as their working directory. A failed startup reports the
selected renderer's error without switching renderers.

To try Direct3D 12, set up [Jacket and MSVC](#build-the-standalone-consumer)
and [SDL3](#set-up-window-and-graphics-tools) on Windows x64. Stop after
the SDL PowerShell block. The [clear fixture](verification/fixtures/clear.jai)
needs a Direct3D 12 device and the Windows SDK. You can skip the Vulkan
SDK and shader build. Run these commands from the repository root.

```powershell
jaic verification/fixtures/clear.jai -import_dir modules -exe build/clear.exe - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Clear build failed' }
Push-Location build
try {
    .\clear.exe d3d12
    if ($LASTEXITCODE) { throw 'Clear check failed' }
} finally {
    Pop-Location
}
```

Look for the adapter name, `PASS Direct3D 12 clears`, and blue and
orange BMPs in `build`. The argument after the lone `-` selects the
renderer at compile time. The argument to `clear.exe` checks which
renderer ran. To try the same source with Vulkan, finish the Vulkan
setup and replace `d3d12` with `vulkan` in both commands.
See the [renderer checks](verification/scenarios/renderers.md) for
diagnostics, startup failures, and repeated window cycles.

## Show the active renderer

The [renderer overlay](examples/external/overlay/main.jai) displays the
active backend, device, format, pixel extent and last-frame draw count.
Build and run it on either backend with the
[overlay scenario](verification/scenarios/renderer-info.md#inspect-the-overlay).

## Animate a sprite

The timed sprite example moves at 100 units per second and displays elapsed
milliseconds and FPS. Copy both Jai source files to an external project and
build `main.jai` with the relocatable project command above. Press Space to
toggle the 30 FPS limit. Press Escape to exit.
[Example sources](examples/external/timing) · [Timing API](modules/mrknlib/timing.md) · [Verification](verification/scenarios/timing.md)

## Run the pointer example

The [pointer example](examples/pointer.jai) draws a blue rectangle centered
on the pointer in a resizable window. Left-click to switch between blue and
orange. Holding the button keeps the color steady. Press Escape or close
the window to quit.

On Windows x64, set up [Jacket and MSVC](#build-the-standalone-consumer)
and [SDL3 and Vulkan](#set-up-window-and-graphics-tools). Run these commands
from the repository root in the same PowerShell session.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/pointer.jai -import_dir modules -exe build/pointer.exe
if ($LASTEXITCODE) { throw 'Pointer build failed' }
.\build\pointer.exe
```

To use Direct3D 12, complete the SDL setup through the first PowerShell
block. Put a [DXIL compiler](shaders/README.md) on `PATH`. Run the
same source with these commands from the repository root.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12
if ($LASTEXITCODE) { throw 'DXIL build failed' }
jaic examples/pointer.jai -import_dir modules -exe build/pointer-d3d12.exe - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Pointer build failed' }
.\build\pointer-d3d12.exe
```

For the other examples, use the same [renderer options](#select-a-windows-renderer).
Keep both formats' shader files with their SHA-256 manifests.
The [2D checks](verification/scenarios/drawing.md) compare the same
frames on both renderers.
See the [pointer checks](verification/scenarios/pointer.md) to verify input,
resizing, and recovery from a missing shader.

## Run the camera example

After the [pointer setup](#run-the-pointer-example), run the
[camera example](examples/camera.jai) from the same folder.

```powershell
jaic examples/camera.jai -import_dir modules -exe build/camera.exe
if ($LASTEXITCODE) { throw 'Camera build failed' }
.\build\camera.exe
```

Move the pointer over a blue square to turn it orange. Tap an arrow key
to pan the camera by 20 world units. Press **I** to double the zoom or
**O** to halve it, within the range 0.5 to 4. Resize the window and
check that the square under the pointer still turns orange. Press **R**
to reset the view or **Escape** to quit.

The example handles the controls. The [2D camera](modules/mrknlib/README.md#2d-camera)
converts points between world and screen coordinates.

## Draw lines and circles

The [shapes example](examples/shapes.jai) connects four teal rings to
an orange destination. Follow the [pointer setup](#run-the-pointer-example)
for your renderer. Rebuild both rectangle shaders
when upgrading. Older versions can draw squares in place of circles.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/shapes.jai -import_dir modules -exe build/shapes.exe
if ($LASTEXITCODE) { throw 'Shapes build failed' }
.\build\shapes.exe
```

Press **I** to set the zoom to 2. The lines and rings grow twice as
thick, and the window edges clip the route. Press **O** to restore
the original scale. Resize the window to see the view stay centered.
Press **Escape** or close the window to quit.

See [drawing lines and circles](modules/mrknlib/README.md#drawing-shapes)
for stroke widths and fills. The [shape checks](verification/scenarios/shapes.md)
also cover drawing over and under translucent sprites.

## Upload textures

Set up [Jacket and MSVC](#build-the-standalone-consumer) and
[SDL3 and your renderer](#set-up-window-and-graphics-tools). The
[texture example](examples/texture.jai) needs no shaders. Run it from
the repository root so it can find the [sample BMP](verification/fixtures/texture.bmp).

```powershell
jaic examples/texture.jai -import_dir modules -exe build/texture.exe
if ($LASTEXITCODE) { throw 'Texture build failed' }
.\build\texture.exe
```

The example briefly opens a window, uploads two textures, and releases
both before closing. It draws no frames. Expect these lines and exit code 0.

```text
Released 2x1 RGBA texture.
Released 3x2 BMP texture.
```

See [textures](modules/mrknlib/textures.md) for row layout, supported
BMP files, and ownership. The [texture checks](verification/scenarios/textures.md)
compare every uploaded channel with the original pixels. For PNG and JPEG
inputs, see the [image loading guide](modules/mrknlib/images.md) and the
[external image example](examples/external/images/main.jai). The
[image format scenario](verification/scenarios/image-formats.md) builds,
moves and runs that example.

## Draw sprites

After the [pointer setup](#run-the-pointer-example), run the
[sprite example](examples/sprites.jai) from the repository root.
It loads the [3 by 2 BMP](verification/fixtures/texture.bmp).

```powershell
jaic examples/sprites.jai -import_dir modules -exe build/sprites.exe
if ($LASTEXITCODE) { throw 'Sprite build failed' }
.\build\sprites.exe
```

The left sprite shows the whole image at 64 times its original size.
The right sprite uses the first two columns. It rotates them 90 degrees
clockwise around their center and reduces the red channel. The bright
red square at the top left appears dark red at the top right.
Press **Escape** or close the window to quit.

See [drawing sprites](modules/mrknlib/textures.md#draw-a-texture) for
the source rectangle, pivot, and tint. The [sprite checks](verification/scenarios/sprites.md)
compare overlapping sprites with an unbatched reference.

## Apply a color effect

The [effects example](examples/effects.jai) draws three peach disks
and tints the middle disk orange with its [own shader](modules/mrknlib/shaders.md).
Follow the [pointer setup](#run-the-pointer-example), then build the program
with its shader compiler. For Direct3D 12, append `-Backend d3d12`.

```powershell
& .\tools\build-project.ps1 -Source examples\effects.jai -OutputDirectory build\effects
.\build\effects\effects.exe
```

Press **Space** to switch the middle disk between orange and green.
The outer disks stay peach. Press **Escape** or close the window to quit.
The [shader checks](verification/scenarios/own-shaders.md) compare every pixel of shapes, textures,
values and 3D shapes with the formulas in their shaders.

Both renderers also have one [ready-made color effect](shaders/README.md#custom-color-effect) that needs no
shader compiler. The [effect checks](verification/scenarios/effects.md) cover it.

## Draw into a texture

The [render target example](examples/targets.jai) draws a 48 by 32 sunset
once per frame and displays it twice. Follow the [pointer setup](#run-the-pointer-example)
for your renderer.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/targets.jai -import_dir modules -exe build/targets.exe
if ($LASTEXITCODE) { throw 'Targets build failed' }
.\build\targets.exe
```

The left image shows the sunset at twice its original size. The right
image scales it by eight. In both images the lighthouse stands on the
left and the sun sets on the right. Press **Escape** or close the window
to quit.

See [render targets](modules/mrknlib/textures.md#render-textures) for scope,
coordinates and ownership. The [target checks](verification/scenarios/targets.md)
cover orientation, blending, resize and release.

## Measure text

The [measurement example](examples/measure.jai) loads the bundled
[6x13 bitmap font](assets/fonts/README.md) and measures two lines of
UTF-8 text without opening a window. It needs no system fonts, Vulkan
SDK, or shaders.

Set up [Jacket and MSVC](#build-the-standalone-consumer). Follow the
[SDL3 setup](#set-up-window-and-graphics-tools) through the SDL
PowerShell block so Jacket can copy `SDL3.dll` next to the executable.
Run these commands from the repository root.

```powershell
jaic examples/measure.jai -import_dir modules -exe build/measure.exe
if ($LASTEXITCODE) { throw 'Measurement example build failed' }
.\build\measure.exe
if ($LASTEXITCODE) { throw 'Measurement example failed' }
```

Expect these measurements for `"Café ?\nA B"`.

```text
1x scale gives 36 by 28 pixels with baselines at 11 and 26.
2x scale gives 72 by 54 pixels with baselines at 22 and 50.
```

See [measuring text](modules/mrknlib/fonts.md#calls) for layout
and lifetime rules. The [measurement checks](verification/scenarios/measure.md)
cover missing glyphs, malformed UTF-8, and font release.

## Draw text

The [text example](examples/text.jai) centers a gold `Café` heading
above two lines of mint text. Follow the [pointer setup](#run-the-pointer-example)
for your renderer.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/text.jai -import_dir modules -exe build/text.exe
if ($LASTEXITCODE) { throw 'Text example build failed' }
.\build\text.exe
```

Look for `é` next to `U+00E9` and `?` next to `U+2603`. The
[bundled font](assets/fonts/README.md) lacks the snowman (`☃`), so
`draw_text` uses a question mark in its place. Resize the window to
see the text stay centered. Press **Escape** or close the window to quit.

See [drawing text](modules/mrknlib/README.md#drawing-text) for alignment,
scale, and tint. The [text checks](verification/scenarios/text.md)
compare the drawn glyphs with their measured positions. The
[built-in font guide](modules/mrknlib/fonts.md) and
[external label example](examples/external/label/main.jai) show how to
draw text without a font file. Follow the
[default font scenario](verification/scenarios/default-font.md) to build
and run it.
Use the [external TrueType example](examples/external/truetype/main.jai)
to load a font at a chosen pixel size. Build and check it with the
[TrueType scenario](verification/scenarios/truetype.md).

## Run the 3D camera example

The [3D camera example](examples/camera3.jai) draws a coral triangle
before a more distant teal triangle. Follow the [pointer setup](#run-the-pointer-example)
for your renderer.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/camera3.jai -import_dir modules -exe build/camera3.exe
if ($LASTEXITCODE) { throw '3D camera example build failed' }
.\build\camera3.exe
```

The white cross starts over the coral triangle. Press **Space** to see
the scene from the right. The cross now sits over teal. Holding **Space**
keeps this view. Two quick taps return to the same view, even if both
arrive between polls. Resize the window and watch the cross stay centered.
Press **Escape** or close the window to quit.

See the [3D view](modules/mrknlib/3d.md#3d-view) for directions and depth.
The [3D camera checks](verification/scenarios/camera3.md) compare both draw
orders, clipping, and the 2D overlay.

## Draw cubes and balls in 3D

The [shapes example](examples/shapes_3d.jai) shows cubes, balls, cylinders,
capsules and their lines on a grid. The camera moves around them. Press **Space**
to stop it. [Cubes and balls](examples/cubes_and_balls.jai) is a small game. Move
the cube with the arrow keys or **WASD**, collect gold balls and stay away from
red ones. Follow the [pointer setup](#run-the-pointer-example) for your renderer.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
foreach ($name in 'shapes_3d', 'cubes_and_balls') {
    jaic "examples/$name.jai" -import_dir modules -exe "build/$name.exe"
    if ($LASTEXITCODE) { throw "$name did not build" }
    & ".\build\$name.exe"
}
```

The [guide to 3D shapes](modules/mrknlib/shapes-3d.md) lists every call. The
[3D shapes checks](verification/scenarios/shapes-3d.md) compare the pictures with
the geometry.

## Draw an indexed mesh

The [mesh example](examples/mesh.jai) uploads one [cube](examples/shared/cube.jai)
and an 11 by 11 arrow texture. It draws the cube twice with different
transforms and tints. Both the geometry and the pixel art are original
to this example.

Follow the [pointer setup](#run-the-pointer-example) for your renderer.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/mesh.jai -import_dir modules -exe build/mesh.exe
if ($LASTEXITCODE) { throw 'Mesh example build failed' }
.\build\mesh.exe
```

Look at the front faces. The mint arrow points up and the peach arrow
points left. Resize the window to see the same view at a new aspect
ratio. Press **Escape** or close the window to quit.

See [meshes](modules/mrknlib/3d.md#meshes) for the arrays, materials and who
releases what. The
[mesh checks](verification/scenarios/mesh.md) compare visible faces,
depth, and texture orientation and trace the shared allocation.

## Load a model

The [models example](examples/models.jai) shows a [cabin](assets/models/cabin.obj), the
box around it and a sign that always faces you. Drop an `.obj`, `.gltf`, `.glb`, `.iqm`,
`.vox` or `.m3d` file on the window to see another model. The cabin and both pictures are
original to this example.

Set up [Jacket and MSVC](#build-the-standalone-consumer) and
[SDL3 and Vulkan](#set-up-window-and-graphics-tools). Run these commands
from the repository root so the example can find the cabin.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/models.jai -import_dir modules -exe build/models.exe
if ($LASTEXITCODE) { throw 'Models example build failed' }
.\build\models.exe
```

For Direct3D 12, follow the [Direct3D setup](#run-the-pointer-example)
and build the same source from the repository root.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12
if ($LASTEXITCODE) { throw 'DXIL build failed' }
jaic examples/models.jai -import_dir modules -exe build/models-d3d12.exe - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Models example build failed' }
.\build\models-d3d12.exe
```

Drag with the left mouse button to look around. The left and right arrow keys turn the
model, and **B** shows or hides its box. Press **Escape** or close the window to quit.

The [model guide](modules/mrknlib/models.md) explains the calls and who frees what. The
[model checks](verification/scenarios/models-3d.md) compare models and billboards with
positions worked out by hand.

## Play an animation

The [animation example](examples/animation.jai) shows a [figure](assets/models/guy/README.md)
that jumps. Press **Space** and it blends into a dance. Up and down change the speed.

Build and run it like the [models example](#load-a-model).

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/animation.jai -import_dir modules -exe build/animation.exe
if ($LASTEXITCODE) { throw 'Animation example build failed' }
.\build\animation.exe
```

The [animation guide](modules/mrknlib/animation.md) explains frames, blending and errors.
The [animation checks](verification/scenarios/animation.md) compare bent bones with places
worked out by hand.

## Light a scene

The [lights example](examples/lights.jai) shows a floor, a cube and a dancing figure under four
lamps. **Y**, **R**, **G** and **B** turn the yellow, red, green and blue one off and on. Its
light is a [shader from raylib](assets/shaders/README.md), so build the program with its
shader compiler. Run it from the repository root so it can find its files.

```powershell
& .\tools\build-project.ps1 -Source examples\lights.jai -OutputDirectory build\lights
.\build\lights\lights.exe
```

Press **Escape** or close the window to quit. The [lighting guide](modules/mrknlib/lighting.md)
explains lamps and materials. The [checks](verification/scenarios/mesh-shaders.md) compare the
light with its formula.

## Show a sky

The [sky example](examples/sky.jai) paints a sky with clouds and a sun and puts it around three
mirrors. The window stays black for about two seconds, because the program paints its sky first.
**Space** stops the camera and starts it again. While it moves, the mouse wheel brings it closer. The
example loads shaders, so build it with their compiler.

```powershell
& .\tools\build-project.ps1 -Source examples\sky.jai -OutputDirectory build\sky
.\build\sky\sky.exe
```

The [cubemap guide](modules/mrknlib/cubemaps.md) explains the calls. The
[cubemap checks](verification/scenarios/cubemaps.md) compare every side with known colors.

## Measure mesh submission and frame time

Inside a 3D view, call `draw_mesh(mesh, material, transform)`. The
[material](modules/mrknlib/3d.md#materials) holds the color and the texture. For
repeated geometry, pass the transforms and tints to
[`draw_mesh_instanced(mesh, material, transforms, tints)`](modules/mrknlib/3d.md#draw-several-copies).
Add `cull = true` to skip copies whose bounds lie outside the camera view. The
[frustum checks](verification/scenarios/frustum.md) compare the visible pixels as the
camera moves past the edges of those bounds. See the
[instance checks](verification/scenarios/instances.md) for ordering and depth across
calls.

Use [`set_texture_filter`](modules/mrknlib/3d.md#the-texture-on-a-mesh) to soften a
textured surface. `.BILINEAR` mixes the four nearest pixels. For a surface that recedes,
call `image_mipmaps(*image)` before `load_texture_from_image(image)`, which then starts
with `.TRILINEAR`. Other textures start with the nearest pixel. The
[filtering fixture](verification/scenarios/filtering.md) shows all three modes in one
frame alongside a sprite and text.

To light a mesh from one direction, copy the [shader for one sun](modules/mrknlib/lighting.md#a-shader-for-one-sun).
If your program still calls `draw_lit_mesh`, the same guide shows
[the new lines beside the old ones](modules/mrknlib/lighting.md#from-the-old-lit-calls-to-a-shader).

Run the [graphics benchmark](verification/scenarios/benchmark.md) on
Windows x64 with Vulkan and Direct3D 12. Compare individual draws with
instancing and measure the cost of culling on each renderer. Check the
native instance counts at 100, 1,000 and 10,000 objects. Compare median
and p95 times with all objects visible and with only a tenth visible.

## Play a sound while drawing

The [sound example](examples/sound.jai) loads one sound file and lets you
play two copies at once. Follow the [pointer setup](#run-the-pointer-example)
for Vulkan or Direct3D 12. Choose a short
[WAV, OGG, MP3, QOA or FLAC file](modules/mrknlib/waves.md#load-a-file). For Direct3D 12,
append `-Backend d3d12` to the shader build and `- mrkn_backend=d3d12` to the `jaic` command.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/sound.jai -import_dir modules -exe build/sound.exe
if ($LASTEXITCODE) { throw 'Sound example build failed' }
$clip = Read-Host 'Path to a sound file without quotes'
.\build\sound.exe $clip
```

Press **A** to play or stop the left pad and **D** for the right pad.
Each pad turns orange while you hold its key and blue while its sound
continues after release. Press **V** to switch both pads between quarter
and eighth volume. Press **Escape** or close the window to quit.
If the device or file is unavailable, the example prints the error
and the pads still respond to your keys.

The left pad plays the loaded sound and the right pad plays an alias of it,
made with [`load_sound_alias()`](modules/mrknlib/README.md#sound). Both share
the samples and have their own position and volume. Closing audio stops and
frees every sound.
The [audio checks](verification/scenarios/audio.md) verify loading and
device recovery. The [playback checks](verification/scenarios/playback.md)
capture the mix to disk while a window responds to input.

## Dependencies and downloads

### Build the standalone consumer

The [standalone consumer](examples/consumer.jai) imports the
[public module](modules/mrknlib/module.jai) with `mrknlib :: #import "mrknlib";`.
It prints a color in the terminal without opening a window.

The tested configuration uses Windows x64 build 26200, MSVC 14.44.35207,
and Windows SDK 10.0.26100.0. Keep the tools outside the checkout.

1. Install [Microsoft C++ Build Tools](https://visualstudio.microsoft.com/visual-cpp-build-tools/)
   with the x64 MSVC tools and the [Windows SDK](https://learn.microsoft.com/en-us/windows/apps/windows-sdk/downloads).
2. Extract `jacket-windows-x64.zip` from [Jacket 0.47.0](https://github.com/matteopolak/jacket/releases/tag/v0.47.0).
   Keep the standard library and DLLs with `jaic.exe`.
3. Open the [x64 Native Tools Command Prompt](https://learn.microsoft.com/en-us/cpp/build/building-on-the-command-line?view=msvc-170).
   For a portable MSVC installation, run its `setup_x64.bat` in Command Prompt instead.
4. Start `powershell -NoProfile -ExecutionPolicy Bypass` in that prompt. It lets
   this one window run the scripts of the library, also where Windows blocks them.
   Change to the repository root.

Set up this PowerShell session. Enter the full folder path without quotes, even
if the path contains spaces.

```powershell
$jacket = Read-Host 'Folder containing jaic.exe'
$env:Path = "$jacket;$env:Path"
$env:JAIC_LINKER = (Get-Command link.exe).Source
jaic --version
```

Check that `jaic` reports `0.47.0`. Build the consumer with one command.

```powershell
jaic examples/consumer.jai -import_dir modules -exe build/consumer.exe
```

If the build succeeds, run the executable and check its exit code.

```powershell
.\build\consumer.exe
$LASTEXITCODE
```

Expect `RGBA 17 83 211 255` and exit code `0`. Each channel in `mrknlib.Color`
is an unsigned byte. Omitting `a` gives a fully opaque color (`255`).
See the [consumer checks](verification/scenarios/consumer.md) to verify a clean
build, paths with spaces, and a missing module.

### Set up window and graphics tools

The standalone consumer needs no graphics tools. For window and renderer
development, use the following packages with the same x64 toolchain.

| Package | Setup |
| --- | --- |
| [SDL 3.4.22](https://github.com/libsdl-org/SDL/releases/tag/release-3.4.22) | Extract `SDL3-devel-3.4.22-VC.zip`. Use `SDL3.lib` and `SDL3.dll` from `lib\x64` together. |
| [Vulkan SDK](https://vulkan.lunarg.com/sdk/home) | For Vulkan, install the Windows x64 SDK 1.4.370.0. |
| [DirectX Shader Compiler](https://github.com/microsoft/DirectXShaderCompiler/releases) | For Vulkan, use `$env:VULKAN_SDK\Bin\dxc.exe` (1.10.0.5607). For Direct3D 12, the Windows SDK copy (1.8.2502.11) also works. [Check the target format](brain/Shader%20compiler.md) before using another copy. |

Jacket supplies [Jai bindings](https://github.com/matteopolak/jacket/blob/v0.47.0/tools/bindings/sources.json)
for `Extensions/SDL3` (SDL 3.4.22), `Vulkan` (headers 1.4.371), and `d3d12`.
The Windows SDK supplies the Direct3D 12, DXGI and DirectComposition import libraries.

For SDL, use the same PowerShell session. Set `JAIC_NATIVE_LIBS` so Jacket
copies the matching `SDL3.dll` next to the executable. `build-project.ps1` keeps
it only if the program imports it. A program that calls `load_font` also links
`freetype.lib`. It comes with Jacket in `native-libs\windows-x64`.

```powershell
$env:SDL3_DIR = Read-Host 'Folder containing SDL lib and include'
$env:JAIC_NATIVE_LIBS = "$env:SDL3_DIR\lib\x64"
$env:Path = "$env:JAIC_NATIVE_LIBS;$env:Path"
$env:LIB = "$env:JAIC_NATIVE_LIBS;$jacket\native-libs\windows-x64;$env:LIB"
$env:INCLUDE = "$env:SDL3_DIR\include;$env:INCLUDE"
```

For Direct3D 12 only, stop here. Check that `Get-Command dxc.exe -All`
finds a compiler for [DXIL](shaders/README.md) before building geometry.
You can skip the Vulkan SDK.

For Vulkan, Jacket looks for `vulkan.lib`. `tools\build-project.ps1` provides
it by itself. The `jaic` commands in this guide need a copy of the SDK import
library under that name in a private folder. Leave the SDK files in place.

```powershell
$env:VULKAN_SDK = Read-Host 'Folder containing Vulkan SDK Bin'
$libDir = "$env:LOCALAPPDATA\Programs\mrknlib\lib\x64"
New-Item -ItemType Directory -Path $libDir -Force | Out-Null
Copy-Item -LiteralPath "$env:VULKAN_SDK\Lib\vulkan-1.lib" -Destination "$libDir\vulkan.lib"
$env:Path = "$env:VULKAN_SDK\Bin;$env:Path"
$env:LIB = "$libDir;$env:VULKAN_SDK\Lib;$env:LIB"
$env:INCLUDE = "$env:VULKAN_SDK\Include;$env:INCLUDE"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
```

Run `vulkaninfo --summary` to list available devices. Use `Get-Command dxc -All`
to locate each shader compiler.

Build the [Vulkan shaders](shaders/README.md) from the repository root.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
```

Expect exit code `0` and the shader modules with their SHA-256 manifests in
`build\shaders`. The [package file list](shaders/README.md#package-files) names
every file and the draws that use it. The
[shader checks](verification/scenarios/shaders.md) cover compiler selection,
the shader interfaces, and failed rebuilds.

To build DXIL from the same HLSL, run
`powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12`.
This writes the same modules with `.dxil` extensions and the same manifests
to `build\dxil`. Direct3D 12 clears work without these files.

### Draw rectangles

Vulkan reads `shaders/rectangle.vert.spv` and `shaders/rectangle.frag.spv`
beside the executable when it first draws a rectangle, line, or circle.
Sprites and text use `sprite.vert.spv` and `sprite.frag.spv` in the same folder.
On Direct3D 12, use the corresponding `.dxil` files in `dxil` beside the
executable. Keep the manifests in the same folder as the shader files.
Clear-only frames need no shaders.

See the [drawing calls](modules/mrknlib/README.md#drawing-shapes) for
coordinates, color, and frame handling. Run the
[rectangle checks](verification/scenarios/rectangles.md) to compare the
rendered pixels with the expected images.

### Run the workspace checks

Install [Python 3.12 or newer](https://www.python.org/downloads/) with `venv` and
`pip`. The commands below create an isolated environment and install
[PyYAML](https://pypi.org/project/PyYAML/) from the
[pinned requirements](verification/requirements.txt) for the contributor form
checks. Run them from the repository root. You can skip the graphics tools for these checks. The task checker needs
[GitHub access](tools/workflow.md#connect-and-read) from a checkout of this
repository. The test suite runs offline.

**Windows (PowerShell)**

```powershell
py -3 -m venv verification\.venv
.\verification\.venv\Scripts\python.exe -m pip install -r verification\requirements.txt
.\verification\.venv\Scripts\python.exe verification\check_tasks.py
.\verification\.venv\Scripts\python.exe -m unittest discover -s verification
```

A successful run prints `Task board valid` and ends with `OK`. For subsequent
checks, rerun the last two commands. The [verification guide](verification/README.md#optional-workspace-checks)
also covers running the GitHub issue checker and workflow tests on other systems.

## What comes next

The [roadmap](brain/Plans/Roadmap.md) targets raylib 6.2 and raymath feature parity
on Windows before game development. The [parity tracker](brain/Plans/Parity.md)
shows current equivalents and gaps. Official Jai is the target. Jacket is the temporary
build toolchain. See the [Jai library audit](brain/Plans/Parity/Jai.md) for reuse decisions
and the [module guide](modules/mrknlib/README.md)
for calls available today.

Every function of raylib 6.2 has a counterpart on Vulkan and Direct3D 12. The calls for 2D
and 3D programs [stay as they are](brain/Plans/Roadmap.md#which-calls-stay-stable). The last
[planned release](brain/Plans/Release-5-8.md) ended with a review of the whole library.
See [how fast it is beside raylib](brain/Plans/Speed.md).

## Release 1

| If you want to | Read |
| --- | --- |
| Understand the library and release criteria | [Product specification](brain/Plans/Specification.md) |
| Check a Windows candidate on both renderers | [Windows verification checklist](verification/scenarios/windows.md) |
| Follow a frame and see what each backend owns | [Architecture](brain/Plans/Architecture.md) |
| Inspect the nine Release 1 phases and their tickets | [Release backlog](brain/Plans/Backlog.md) |
| Review the completed Release 1 workflow | [Release 1 coordinator prompt](brain/Plans/Start.md) |

## Workspace

Track [engineering tasks](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) and
[release progress](https://github.com/markinspencer/mrknlib/milestones) on GitHub. Use the [workflow guide](tools/workflow.md) for issue numbers, phase labels and review steps.
[Report a bug, suggest a feature or start a discussion](https://github.com/markinspencer/mrknlib/issues/new/choose).
See [Contributing](CONTRIBUTING.md) for guidance.

The [project index](brain/Index.md) links to the specification, design decisions,
feature tracker and release plans. You can also open `brain/` in Obsidian.

See the [verification guide](verification/README.md) for consumer and workspace checks.
