# Verify 3D views on Windows

This checks in a real window how 3D views share their depth and how lines,
transparent colors, blend modes, clips and render textures work in them. The
[camera view scenario](camera-views.md) checks the camera itself.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/views-3d/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/views-3d-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/views_3d.jai -import_dir modules -exe "$package/views_3d.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/views_3d.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern 'matched$|^PASS|Validation|VUID|SYNC-HAZARD|D3D12 (ERROR|WARNING)'
}
```

Expect 48 matches on Vulkan, 24 on Direct3D 12, `PASS 3D views` and no
validation message. The [fixture](../fixtures/views_3d.jai) compares every pixel
with zero tolerance. It draws all scenes three times: at 400 by 200, after a resize
to 420 by 240, and at 400 by 200 in a second window.

An orthographic camera shows one unit of the world as one pixel, so every position
below is a pixel counted from the top left. Everything in magenta must stay hidden.

## Scenes on both renderers

| Picture | Expected result |
| --- | --- |
| `shared-depth` | The blue square at distance 100 from the first view covers a red one at 200 from the second. A 2D rectangle between the views covers blue. Gold at 99 in the second view covers that rectangle, magenta at 101 does not show. At equal distance the later triangle, mesh and instance win. Triangles without area return `true` and draw nothing. |
| `edges-of-depth` | With planes at 1 and 101, squares and lines at exactly 1 and 101 are visible. At 0.999 and 101.001 they are not. A line that crosses a plane ends there. |
| `clearing` | `clear_background` between two views lets green at distance 300 show where the first view was at distance 10. On Vulkan a clear inside a clip does the same for its part only: yellow stops at column 200. |
| `lines` | Each line has one pixel per column or row and stops before its end point. A line behind the blue square is hidden by it. A line of 20,000 pixels crosses the window. A line that starts behind a perspective camera reaches the bottom edge, and one straight through the camera is invisible. A line exactly between two pixels takes the left or the lower one in both directions, as raylib does. |
| `isometric-cube` | A cube with edges of 78.4, seen from (1, 1, 1). Three faces with straight borders. All nine visible edges are 64.013 pixels long. |
| `refusals` | Each refused call has one mistake and gives the documented error. The view stays open, and what was drawn before and after it is visible. |
| `after-canceled-view` | After a frame that ended with an open view, the next one has fresh depth. |
| `refusals-on-direct3d12` | On Direct3D 12 only. Transparent 3D colors, 3D in a render texture and its depth give the error that they need Vulkan. |

## Scenes on Vulkan

| Picture | Expected result |
| --- | --- |
| `blending` | Red with alpha 128 over blue 255 gives (128, 0, 127). Drawn far to near, both transparent squares show, (132, 70, 9) where they overlap. Drawn near first, the far one is hidden there. `.ADDITIVE` around and inside a view gives (100, 50, 20) + (50, 100, 60) = (150, 150, 80) for triangles, meshes, instances and lit meshes. After `end_blend_mode` in the open view a triangle replaces the color again. |
| `clipping` | A clip around a view and clips inside a view cut triangles, lines, meshes and instances at the same pixels as in 2D. |
| `target-and-window` | The same scene in the window and in a 160 by 160 render texture looks the same. |
| `tall-target` | A new depth is red 255. In a 50 by 150 target squares stay square. With planes at 1 and 101 the depth picture shows 0 at distance 1, 51 at 21 and 255 at 101, as a 2D picture and on a mesh. The target and its depth cannot be drawn into themselves. |
| `empty-window`, `kept-depth` | A square from one frame still covers a farther one drawn in the next. A clear, a clear inside a clip and a resize start the depth over. |
| `reading` | Reading a target and making smaller levels for it while the window and the target wait to be drawn, inside an open view, leaves both pictures whole, although the target was drawn first. A mesh that is already released still shows. |
| `colors-above-white` | A view in a target before `begin_drawing()`. Three times 200 in a target with 16 bit colors, drawn with a tint of 51, gives 120. |
| `after-canceled-target` | A canceled frame leaves no depth in its render texture. |

## Check that the scenes catch mistakes

In a disposable copy of `modules`, undo one of these at a time. The named picture
must fail.

| Change | What fails |
| --- | --- |
| `LESS_OR_EQUAL` to `LESS` in the Vulkan pipelines | `shared-depth` |
| Clear the depth at every view | `shared-depth` |
| Keep `window_has_depth` from the frame before | `edges-of-depth` |
| Leave out `clear_window_depth()` in `clear_background` | `clearing` |
| Clear the depth of the whole window inside a clip | `clearing` |
| Continue a batch with another clip | `clearing` |
| Continue a batch with another blend mode | `blending` |
| Take the pixel to the right of a line between two pixels | `lines` |
| Leave out the exchange of the ends or corners of a line | `lines` |
| Use the size of the window for a view in a render texture | `target-and-window` |
| Never clear the depth of a render texture | `target-and-window` |
| Clear only the color of a render texture that has a depth | `kept-depth` |
| Leave out one of the `keep` calls for triangles, meshes, instances or lit instances | `reading` |
| Leave out the check for an open view in `begin_mode_3d`, `clear_background`, `begin_texture_mode` or `end_texture_mode` | The refused call returns `true` |
| Leave out the check for the target itself when a mesh uses a texture | The refused call returns `true` |
