# Verify pictures for both eyes on Windows

This checks in a real window that the stereo mode draws everything for both eyes, at the
calculated places and like raylib 6.2. The [guide](../../modules/mrknlib/stereo.md) explains the calls.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). The comparison needs the
raylib library bundled with Jacket, for the linker and in `PATH`. Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/stereo/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_LOADER_DEBUG = 'layer'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($fixture in 'stereo', 'stereo_raylib') {
        $output = New-Item -ItemType Directory "$run/$fixture-$backend"
        $package = "build/$fixture-$backend"
        powershell.exe -NoProfile -File tools/build-project.ps1 -Source "verification/fixtures/$fixture.jai" -Backend $backend -OutputDirectory $package
        if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
        & "$package/$fixture.exe" $output.FullName > "$output/scene.log" 2>&1
        if ($LASTEXITCODE) { throw "Check $output/scene.log" }
        Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|matched$|from their places$|differ$|raylib|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
    }
}
```

On Vulkan, check that `VK_LAYER_KHRONOS_validation` loaded and reported no errors or warnings.
On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.

## Places and scenes

Expect 22 matches on each renderer and `PASS stereo mode`. The [fixture](../fixtures/stereo.jai)
compares every pixel with zero tolerance. Its own config shows one unit of the world as one pixel. The left eye
sees everything 3 pixels further right, the right eye 5 pixels further left and 4 pixels lower.
So the place of each square in each half is known. Everything in magenta must stay hidden. It draws the scenes at
400 by 200 and at 453 by 240, where the last column stays empty.

| Picture | Expected result |
| --- | --- |
| `solids` | Triangles, meshes, copies with a color each and lines in both halves, cut at the middle and at the borders. Nearer drawings hide farther ones, also between the mode and the normal views before and after it. |
| `own-shaders` | Meshes and copies with shaders that read `mvp` or `matView` and `matProjection`. Shapes, lines and 2D shapes under `begin_shader_mode`. |
| `flat` | 2D shapes, outlines, a texture and lines, also under a 2D camera, with Y growing up from the middle of each half |
| `blending` | Transparent green over blue, and `.ADDITIVE`, inside the mode |
| `clips-and-clearing` | `clear_background` clears both halves, inside a clip only its part, and starts the depth there again. A clip across the middle cuts both halves at the same columns of the window. |
| `edges-of-depth` | The right eye starts to see at 1.5. A square at 1.4 and 2D drawings at 1 show only to the left eye. A square at 3999 shows, one at 4001 does not. |
| `targets` | A render texture that is opened inside the mode has its own mode. Another one gets a normal picture, and a mesh shows it to both eyes. The mode of the window goes on afterwards. The width of 161 leaves the last column empty. |
| `one-shader-in-two-places` | One shader draws in the window for both eyes, in a render texture of the same size without the mode, and in the window again. |
| `reading-while-recording` | Reading another texture in the middle of the mode loses nothing. |
| `refusals` | Each refused call has one mistake and gives the documented error. What was drawn before and after it is visible. Numbers that become infinite in an eye leave no pixel. |
| `resized` | The window changes its size inside the open mode. The drawings before it, also a 2D rectangle, and after it fit the new halves. |
| `restored` | The window is minimized inside the open mode and comes back in the next frame. |

The last part looks at six known points from a turned camera, with the config of the example headset of raylib and with the same eyes
turned outward by 0.2 radians. The fixture multiplies camera, `view_offset` and `projection` itself. The middle of each mark
must lie less than half a pixel from this place in a picture of 1001 by 500 pixels.

## Compare with raylib

The [comparison](../fixtures/stereo_raylib.jai) draws each scene with raylib in a hidden window first. Expect `PASS stereo mode like raylib`.

- All 76 numbers of a config, for four headsets and two pairs of clip planes. They may lie at most 3 steps of a `float32` away.
  Observed: 588 of 608 are equal, the others are 1 step away.
- Seven scenes. A pixel counts as moved if raylib has its color beside it and the other way round. At most one of 1000 pixels
  may be moved, and at most 10 may be different. Thin lines cause them, also in the first scene, which does not use the mode.

| Picture | Scene | Moved | Different |
| --- | --- | ---: | ---: |
| `one-view` | The scene of raylib's example, 2160 by 1200, without the mode | 426 | 0 |
| `simulator` | The same scene for both eyes | 572 | 0 |
| `simulator-odd-width` | 801 by 450 | 120 | 0 |
| `mono-around` | Normal views and a 2D rectangle before and after the mode | 120 | 0 |
| `kinds` | Copies with an own shader, a mesh, a ball of lines and a line that leaves the picture | 193 | 3 |
| `flat` | 2D shapes, a text and outlines under a small zoom | 222 | 1 |
| `clipped` | A clip across the middle, with a clear in it | 65 | 0 |

raylib gets three calls more to show what it is meant to show. It sends its waiting drawings before and after the mode, and it
draws the back sides of triangles in `flat`. Without them raylib shows 2D drawings only once and hides filled shapes.

## Check that the scenes catch mistakes

In a disposable copy of `modules`, change one of these at a time. The named picture must fail.

| Change | What fails |
| --- | --- |
| Give the left half to the right eye in `part_of_eye` | `solids` |
| Use the config of the left eye twice, or leave out `view_offset` | `solids` |
| Keep `cull` of `draw_mesh_instanced` in the mode | `solids` |
| Calculate the pixels of thin lines for the whole width | `flat` |
| Put lines and filled 2D shapes into the same batch | `flat` |
| Give both eyes the same values in a shader | `own-shaders` |
| Give shaders the `matView` of the camera | `own-shaders` |
| Forget where the depth of the window started | `own-shaders` |
| Leave out `show_to_both_eyes` in `clear_background` | `clips-and-clearing` |
| Draw 2D shapes before the near plane | `edges-of-depth` |
| Leave out `show_to_both_eyes` in `begin_texture_mode`, or `start_recording` in `end_texture_mode` | `targets` |
| Keep the eyes of the window and of a render texture in one place | `targets` |
| Leave out `eyes == seen` in `prepared_setup` | `one-shader-in-two-places` |
| Leave out `show_to_both_eyes` before a texture is read | `reading-while-recording` |
| Leave out the refusal of 2D drawings for turned eyes, or of `end_texture_mode` in the open mode | The refused call returns `true` |
| Leave out `show_to_both_eyes` when the window changes its size | `resized` |
