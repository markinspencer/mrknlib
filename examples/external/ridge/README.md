# Build Signal Ridge

Signal Ridge is a standalone Jai project for Windows x64. The same source
runs on Vulkan and Direct3D 12. It draws one lit model, a solid backplate
and rail, and 24 textured markers. The
[pointer quickstart](../../../verification/scenarios/first-use.md#start-the-pointer)
starts with a rectangle and needs no 3D assets.

## Build and run outside the library

Set up [Jacket 0.47.0 and x64 MSVC](../../../README.md#build-the-standalone-consumer),
then the [graphics tools](../../../README.md#set-up-window-and-graphics-tools)
for your renderer. Use SDL 3.4.22 and DXC. Vulkan also needs the Vulkan SDK.
Use the environment setup steps in a single PowerShell session. Start in the
mrknlib checkout or extracted source directory. Set `$backend = 'd3d12'` to
select Direct3D 12.

```powershell
$lib = $PWD.Path
$backend = 'vulkan'
$project = Join-Path $env:TEMP ("Signal Ridge " + [guid]::NewGuid())
$assets = New-Item -ItemType Directory -Path "$project\assets"
Copy-Item -Path "$lib\examples\external\ridge\*.jai" -Destination $project
Copy-Item -LiteralPath "$lib\assets\images\patches.jpg","$lib\assets\images\alpha.png" -Destination $assets.FullName
Copy-Item -LiteralPath "$lib\assets\shaders\sun.vs","$lib\assets\shaders\sun.fs" -Destination $assets.FullName
Set-Location -LiteralPath $project
& "$lib\tools\build-project.ps1" -Source .\main.jai -Backend $backend
.\build\main.exe
$LASTEXITCODE
```

The program prints the renderer, `VULKAN` or `D3D12`, and the device name.
To try the other renderer, run `Set-Location -LiteralPath $lib` and
repeat the block with the other `$backend` value. Each run creates a new project.

The builder compiles the public Jai import and stages the executable,
SDL DLL, shaders and the project's `assets` folder under `build`. Vulkan
shaders go in `build\shaders` and Direct3D 12 shaders in `build\dxil`.
The light on the model comes from the
[shader for one sun](../../../modules/mrknlib/lighting.md#a-shader-for-one-sun)
in `assets`. The program compiles it at the start.
The [two images](../../../assets/images/README.md) are redistributable grids.
The geometry and the checker texture are generated in Jai. The overlay uses
mrknlib's default font. Close the window or press Escape for exit code 0.

| Control | Action |
| --- | --- |
| Arrow keys | Orbit the model horizontally or vertically |
| W / S | Zoom in / out |
| Home | Reset the camera |
| F | Switch between nearest sampling and smooth sampling |
| L | Move the directional light to the opposite side |
| R | Reject one model draw, then retry it on the next press |

The texture's red, green and blue patches belong above its gold, purple
and cyan patches. The cyan rail crosses in front of the model. The dark
backplate stays behind it even though it is drawn later. The marker bank
uses the same quad 24 times. Press F to compare nearest level-zero samples
with trilinear mip samples. Watch the small PNG in the footer move as
the overlay reports the current sampling mode and FPS.

## Turn on renderer diagnostics

In the same session, set these variables before you launch the program.
For Vulkan, load the validation layer from the Vulkan SDK.

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
```

The layer prints the checks it enabled, then any warnings and errors.
For Direct3D 12, request the debug layer.

```powershell
$env:MRKN_D3D12_DEBUG = '1'
```

Expect `Direct3D 12 debug layer enabled.` at startup. After you close the
window, expect equal shutdown fence values and `device references 0`.
[Debug layer requirements](../../../verification/scenarios/renderers.md#inspect-diagnostics)

## Move the package and recover from errors

Close the program first. Move the whole package and launch from the source
directory. The asset lookup starts beside the relocated executable.

```powershell
Move-Item -LiteralPath .\build -Destination '.\Moved package'
& '.\Moved package\main.exe'
$LASTEXITCODE
```

To check a missing asset, rename the installed JPEG and launch again.
Expect exit code 1 and a diagnostic naming `assets/patches.jpg` in the
moved package. Restore the JPEG and launch again.

```powershell
Rename-Item -LiteralPath '.\Moved package\assets\patches.jpg' -NewName 'patches.jpg.saved'
try {
    & '.\Moved package\main.exe'
    if ($LASTEXITCODE -ne 1) { throw 'Expected the missing JPEG error' }
} finally {
    Rename-Item -LiteralPath '.\Moved package\assets\patches.jpg.saved' -NewName 'patches.jpg'
}
& '.\Moved package\main.exe'
```

Press R once. The model draw uses an infinite width for this exercise
and reports `The transform of a mesh must be finite.` in the terminal. The finished
frame still has the rail, backplate, markers and measured
`Draw rejected - press R to retry` label. Press R again. The same mesh and
texture draw with the right width in the same window, and the label changes
to `Draw recovered`. Press F to return to the filter and FPS label.

## Add a textured instance

Edit `main.jai` in the external project. Inside `draw_scene`, insert this
block after the checked draw of `scene.copies`, before the backplate.
It adds one more checker under the near end of the bank.

```jai
    checker_place := panel_at(0.70, -1.62, 0, 0.26, 0.26);
    ok, error = m.draw_mesh(scene.quad, scene.pattern, checker_place);
    if !ok return error;
```

Run the build command again and launch the new `build\main.exe`.
The added checker shares its material with the bank, so F changes the filter of
both. The generated checker has all smaller levels and can use `.TRILINEAR` as it
recedes. The JPEG has one level and uses `.BILINEAR`.
[The texture on a mesh](../../../modules/mrknlib/3d.md#the-texture-on-a-mesh)

## Convert a model

The ridge is one indexed mesh with a normal per vertex and one JPEG
material. Its facets duplicate vertices at hard edges. When importing a
mesh, convert coordinates before uploading and keep the world placement
in the matrix of the draw.

1. A source mesh with +Z away from the viewer can use the reflection
   `(x, y, z) → (x, y, -z)` for positions and normals. Take the triangle
   with positions `(-1.2, -1.5, 0)`, `(-0.4, -1.5, -0.72)` and
   `(-0.4, 1.5, -0.72)`, a source normal `(-0.9, 0, -1)` and indices
   `[0, 2, 1]`. Reflection changes the two negative Z positions to
   `+0.72` and the normal to `(-0.9, 0, 1)`. Swap the last two indices
   to `[0, 1, 2]` so the converted face is counterclockwise from the front.
   These are the first three vertices and triangle in `geometry.jai`.
   Keep normalized UVs with `v = 0` at the top. For bottom-origin UVs, use
   `1 - v` during conversion.
2. The scene scales the model axes by `(1.5, 0.88, 0.75)`. Its normal
   transforms by the inverse transpose, giving
   `(-0.9 / 1.5, 0, 1 / 0.75)` before normalization, or approximately
   `(-0.410, 0, 0.912)` as a unit vector. Put the object-space normal into
   `normals` of the mesh and the scale into the matrix of `draw_mesh`. The
   shader applies this transform on draw. Bake it into the supplied normal only when
   baking the corresponding scale into the positions.
3. An authored linear RGB channel of `0.5` encodes to about `0.735` in
   sRGB, or byte `188`. Use the encoded byte for an authored sRGB tint,
   with alpha `255`. The renderer multiplies normalized encoded texture
   and tint bytes by its lighting factor. A factor of `0.5` on byte
   `188` gives about `94`. A linear-light calculation of `0.5 × 0.5`
   would encode to about `137`. Match the renderer's color convention
   when porting a shaded reference. The example uses a white tint on the
   JPEG and changes the light direction to show the transformed normals.
   [The values of this shader](../../../modules/mrknlib/lighting.md#a-shader-for-one-sun)

## Compare with the first-use caller

The [#55 trial](../../../verification/scenarios/first-use-reference.md#apply-the-choice-to-the-scene)
used an explicit frame owner, an unlit quad and nearest sampling. The
trial moved the white placeholder texture out of the caller and into
the prototype. Signal Ridge draws its solid panels with a material
without a texture. Its `draw_frame` call handles polling, ready-frame input
and timing, and presentation. The caller still owns its loop, scene
update and deferred releases.

The [earlier external integration](../../../brain/Plans/API-review.md#remove-work-from-the-caller)
also copied shader build tools, parsed renderer strings and grouped faces
by normal for CPU lighting. Use the library builder by path, read the
`renderer_info()` fields as typed data, and upload one mesh with normals
per material. Each successful upload or file load in
[`main.jai`](main.jai) has a matching deferred release before window
shutdown.

For manual presentation or updates while minimized, keep `update` and
`draw_scene`, poll once yourself, then call `begin_frame`. Run the
camera update with current frame timing after a ready begin. Finish with
`end_frame(owner)` and defer `cancel_frame(owner)` to cover early returns.
See the [explicit frame example](../../../modules/mrknlib/frames.md#own-a-frame-explicitly).
A host that already consumes SDL events can keep the same `draw_frame`
block. Open the window with `init_window_for_host_events`, forward each
event through `sdl_events` and finish the poll before drawing. The host can
then read the wheel itself. Apply presses such as F, L and R once after
`end_poll()`, and wait in the host when a draw returns `.SKIPPED`. See the
[host event guide](../../../modules/mrknlib/events.md#run-the-host-example).
