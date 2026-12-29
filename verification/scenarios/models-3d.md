# Verify models, boxes and billboards on Windows

This checks in a real window that models from files stand where they should, with the
right parts, colors and materials, and that billboards face the viewer. The
[OBJ](obj.md), [glTF](gltf.md), [IQM](iqm.md), [VOX](vox.md) and [M3D](m3d.md) scenarios
check the readers themselves.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/models-3d/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/models-3d-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/models_3d.jai -import_dir modules -exe "$package/models_3d.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/models_3d.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|matched$|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
}
```

On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.

Expect 42 matches on each renderer, `PASS models`, the line that loads
`VK_LAYER_KHRONOS_validation` on Vulkan and no Vulkan validation errors or warnings. The
[fixture](../fixtures/models_3d.jai) compares every pixel with zero tolerance, once in a
first window and once more after it was closed and opened again.

An orthographic camera shows one unit of the world as one pixel, so positions are pixels
counted from the top left. Everything in magenta must stay hidden.

## The model with three arms

The [fixture](../fixtures/arms.jai) writes the same model as an OBJ, a GLB, an IQM, a VOX
and an M3D file. It has three boxes with a material each. In the VOX file the boxes are voxels in a single
mesh, a quarter as large.

| Arm | From | To | Color |
| --- | --- | --- | --- |
| Red | (0, 0, 0) | (6, 1, 1) | (204, 51, 51) |
| Green | (0, 1, 0) | (1, 4, 1) | (51, 204, 102) |
| Blue | (0, 0, 1) | (1, 1, 3) | (51, 102, 204) |

The arms have different lengths, so each turn gives another picture. After 90 degrees
about X a point (x, y, z) is at (x, -z, y), about Y at (z, y, -x) and about Z at (-y, x, z).
The tables in the fixture follow from that, not from the calls.

The GLB also has three animations without a skin. Each turns the model by 90 degrees in
one second, about X, Y and Z. The M3D file has the same three animations with a bone.
Another M3D file has pictures in place of the colors, and one has a material for each way to
name a picture.

## Pictures

| Picture | Expected result |
| --- | --- |
| `quarter-turns` | The arms without a turn and after 90 degrees about each axis. With the scale (10, 20, 5) the model is scaled before it turns and moves. Two models have a `transform` that comes before the call. A tint of (100, 200, 50) gives (80, 40, 10), (20, 160, 20) and (20, 80, 40). An axis of length 0 does not turn, and a scale of 0 shows nothing. |
| `kinds-of-files` | All files look the same, also after a turn. The VOX model is drawn four times as large. |
| `shared-pictures` | An M3D file whose three materials use the same picture twice each, and a damaged one. The program gives each file only once, and one warning names the damaged one. All arms have the color (150, 60, 210) of the picture. They keep it after one of the materials is unloaded. |
| `animations-of-files` | The GLB stands still, turned about each axis by the last frame of its animations, and still again in the first frame, all in one frame of the window. The M3D file below it does the same. |
| `front-of-the-cabin`, `back-of-the-cabin` | [cabin.obj](../../assets/models/cabin.obj) with a texture of 2 by 4 colors in perspective. The wall covers the columns 160 to 351 and the rows 160 to 255, with four rows of two colors. The gable is orange with its tip in row 96. The back is red. |
| `materials-of-a-model` | The red arm turns blue with another material. A model that the program put together shows an own material and an empty one, which is white and takes the tint. |
| `materials-of-a-file` | A material file with two materials: a picture with 4 by 2 colors, and the color (255, 204, 51). A file that is missing, damaged, without a material or with another ending gives an error and an empty list. |
| `exported-meshes` | A folded sheet of 3 triangles as it is, saved and loaded as an OBJ, and compiled from its Jai file. All three show the same picture. Then a generated cube and its OBJ. The picture on a generated cube is upside down, as in raylib. |
| `refused-models` | Every refused model has one mistake and gives the documented error. No part of it shows, although only its last mesh is wrong. One uses an unloaded material whose maps are gone. After its mesh gets another material, it shows. The models drawn after it are in the right order, although the frame before was nearer. |
| `transparent-model` | A tint with alpha 51 shows a fifth of each color. |
| `edges-of-models` | The edges of a square with its diagonal, 41 by 41 pixels and one pixel wide: in gold, with a material and a tint, behind a nearer box and in front of a farther one, clipped, and in a render texture. The front of a generated cube and of its OBJ looks the same. From behind the square shows nothing. A model with the same material, drawn after the edges, is filled. |
| `refused-edges` | Outside of a view, an unloaded model, a position that is not finite and an unloaded texture. A model drawn afterwards is filled. |
| `bounding-boxes` | Two outlines, one pixel wide. One box has its corners swapped. |
| `billboards-from-all-sides` | Seven cameras look at the middle from the front, the back, both sides, between two sides, 60 degrees above and 60 degrees below. The picture with 4 by 2 colors is upright and not mirrored each time. From 60 degrees it is half as high. From straight above only the billboard with an own `up` shows. |
| `parts-of-a-picture` | Mirrored in both directions, through `size` and through `source`. A single color, a tint, an origin in the lower left corner, a turn by 90 degrees about the origin (10, 10), and an `up` of length 2 that doubles the height. |
| `hundred-parts` | 100 different parts of one texture in one frame, twice |
| `billboard-of-a-render-texture` | The upper half of the render texture is at the top. |
| `billboards-around-a-reading` | A model and three billboards in the window, and one billboard in a render texture that the program reads in the middle of the frame. Each shows its own part of the picture. |
| `depth-of-billboards` | The nearer billboard and the billboard before a solid box win in any order. A billboard hides what is drawn later behind its transparent half, and shows what was drawn earlier. |
| `refused-billboards` | Dead and empty textures, wrong numbers and a camera without a direction. |

The fixture also compares these numbers.

- The box of the arms reaches from (0, 0, 0) to (6, 4, 3). After a turn by 45 degrees
  about Z it is 7.07 wide and high.
- Two models share a triangle with its box from (1, 1, 1) to (3, 3, 1). After the first is
  unloaded, the box of the second is zero. So is the box of a model with a live and an
  unloaded mesh.
- Seven materials of an M3D file name a picture each: `inside` and `inside.tga` are in the
  file, `beside.png`, `beside.tga` and `plain` lie beside it, where `beside` and `plain` are
  named without an ending. Each texture has the color of its picture. `gone` and `../paint`
  stay without a texture and give a warning each. The program gives each file only once.
- All wrong file names give their error and a model without meshes and with one material.
- It loads the cabin and all files with the arms, draws and unloads them, twenty times. Their meshes are refused
  afterwards. The memory debugger of Jai's `Basic` module finds no array that is left.

## Check a graphics card that cannot draw edges

The profiles layer of the Vulkan SDK hides the feature `fillModeNonSolid`, as the
[profile](../fixtures/no_edges/VP_MRKNLIB_no_edges.json) says. Run this after the script
above, in the same PowerShell.

```powershell
$output = New-Item -ItemType Directory "$run/no-edges"
$profiles = (Resolve-Path verification/fixtures/no_edges).Path.Replace('\', '/')
"khronos_profiles.profile_dirs = $profiles", 'khronos_profiles.profile_name = VP_MRKNLIB_no_edges',
    'khronos_profiles.simulate_capabilities = SIMULATE_FEATURES_BIT' | Set-Content -Encoding ascii "$output/vk_layer_settings.txt"
jaic verification/fixtures/no_edges.jai -import_dir modules -exe build/models-3d-vulkan/no_edges.exe - mrkn_backend=vulkan
if ($LASTEXITCODE) { throw 'Fixture build failed' }
$env:VK_LAYER_SETTINGS_PATH = "$output/vk_layer_settings.txt"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_KHRONOS_profiles'
& build/models-3d-vulkan/no_edges.exe $output.FullName > "$output/scene.log" 2>&1
$failed = $LASTEXITCODE
Remove-Item Env:VK_LAYER_SETTINGS_PATH
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
if ($failed) { throw "Check $output/scene.log" }
```

Expect one match and `PASS without edges`. Two solid cubes show, and `draw_model_wires`
returns its error. Without the layer the fixture fails, because the call works.

## Check that the scenes catch mistakes

In a disposable copy of `modules` and `shaders`, make one of these changes at a time.

| Change | What fails |
| --- | --- |
| Turn before the scale, turn the other way, scale the position, or take the angle in radians | `quarter-turns` |
| Leave out `model.transform` or apply it after the call | `quarter-turns` |
| Leave out the tint or put it in the place of the color | `quarter-turns` |
| Take the material with the number of the mesh, or always the first one | `quarter-turns`, `kinds-of-files` |
| Take the name of a file as it is, with capital letters | The file `arms.GLB` does not load |
| Read a shared picture of an M3D file again for each use | The warnings of the file with the damaged picture |
| Read `beside.png` once to see if it exists and then again | `the picture 'beside'` |
| Decode a picture in an M3D file without the ending of its name | `the picture 'inside.tga'` |
| Keep the meshes, the drawings or the depth of a refused model | `refused-models` |
| Draw an unloaded model, or trust `mesh_material` | The call that must be refused returns `true` |
| Leave out the check for unloaded materials | `a model that uses an unloaded material is not valid`. If only `draw_model` lacks it, the fixture ends with an access violation. |
| Leave out the check for unloaded meshes in the box | The box of a model with an unloaded mesh |
| Move only two corners of the box with `model.transform` | The box of the turned arms |
| Start the box at the origin | The box of the blue arm |
| Take a fixed direction for the billboard, or the `up` of the camera | `billboards-from-all-sides` |
| Leave out the origin, the turn, the length of `up` or a mirrored side | `parts-of-a-picture` |
| Keep one square for all parts of a picture | `billboards-from-all-sides` |
| Keep a square from the closed window | The second window |
| Start a box with swapped corners at `min`, as raylib does | `bounding-boxes` |
| Forget the meshes or the lists of a model in `unload_model` | The twenty rounds |

## Check the example

Build and run the [models example](../../README.md#load-a-model) on both renderers.

1. The cabin stands on the grid with a roof, a door and a window. The green box touches
   it on all sides, and the sign points at it.
2. Hold the right arrow key. The cabin turns, and the box grows and shrinks with it.
3. Press **B**. The box goes away.
4. Drag with the left mouse button. The sign always faces you, and the cabin hides it
   when you look from the other side.
5. Drop a `.glb`, `.iqm`, `.vox` or `.m3d` file on the window. It takes the place of the cabin at the
   same size. Drop another file, such as a text. The model stays, and the last line shows
   the error.
