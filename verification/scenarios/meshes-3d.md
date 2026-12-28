# Verify meshes and materials on Windows

This checks in a real window how meshes and materials look, what happens when they
change or are released, and who frees what. The [3D view scenario](views-3d.md)
checks depth, clips and blend modes.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/meshes-3d/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/meshes-3d-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/meshes_3d.jai -import_dir modules -exe "$package/meshes_3d.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/meshes_3d.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|matched$|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
    if ($backend -eq 'd3d12') {
        $shutdown = Select-String -LiteralPath "$output/scene.log" -Pattern '^Direct3D 12 shutdown fence '
        if (!$shutdown -or ($shutdown.Line -notmatch 'device references 0$')) { throw "Check device references in $output/scene.log" }
    }
}
```

On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.
Every shutdown line must end with `device references 0`. A nonzero count can mean
that a readback buffer survived shutdown.

Expect 60 matches on each renderer, `PASS meshes`, the line that loads
`VK_LAYER_KHRONOS_validation` on Vulkan and no Vulkan validation errors or warnings. The
[fixture](../fixtures/meshes_3d.jai) compares every pixel with zero tolerance. It
runs all scenes three times: at 400 by 200, after a resize to 420 by 240, and at 400
by 200 in a second window. Each run on either renderer checks `changed-many-times` three
times under the same name, so the 60 matches leave 54 pictures.

An orthographic camera shows one unit of the world as one pixel, so every position
below is a pixel counted from the top left. Everything in magenta must stay hidden.
The panel texture has red and green in the upper row, blue and gold in the lower one.

## Scenes

| Picture | Expected result |
| --- | --- |
| `hand-made` | A triangle from two arrays shows the panel texture, although the arrays were overwritten after the upload. One without texture coordinates is orange, and one with an empty material white. A panel with the material color (255, 128, 0) has no blue and half the green. |
| `many-new-meshes` | Upload 800 meshes before drawing, three with 300,000 unused vertices. Overwrite the arrays and release 16 meshes. The other 784 show red, green, blue and gold squares in their own cells of a 40 by 20 grid. The 16 empty cells stay clear. |
| `copies`, `copies-in-view` | 10,000 rectangles of 2 by 3 pixels in 200 columns and 50 rows, sky blue and gold like a chessboard. The lists begin with 101 copies left of the window, and both lists are overwritten after the call. With `cull = true` the picture is the same, so each copy keeps its own tint. |
| `copied-values` | Changes to the material and the matrix after the call do not count. A matrix with all 16 numbers doubled shows the same square. `triangle_count = 1` shows one of two triangles, 0 none. |
| `smaller-levels` | A 4 by 4 texture with a red, a green and a blue level shows red at 4 pixels, green at 2 and blue at 1. At 3 pixels `.BILINEAR` stays red, because it does not mix two levels. |
| `repeating` | Texture coordinates from -1 to 2 with all four wrap modes, single and as copies, large with `.POINT` and small with `.BILINEAR`. A square with the coordinate 1 at every corner shows the first pixel (red). |
| `refusals` | Each refused upload and drawing has one mistake and gives the documented error. What was drawn around them is visible. |
| `pictures-after-an-update` | Two textures change, once before their first drawing and once while a sprite still waits for the old picture. One loses its last transparent pixel and is red on the mesh. The other gets red pixels again, but its smaller levels are transparent. At one pixel its mesh shows the background. |
| `released-before-the-frame-ends` | A mesh, its material and its texture that are released right after the drawing still show. The next mesh does not take their place. |
| `after-a-canceled-frame` | A frame that ended with an open view leaves nothing behind. A change made in it stays. |
| `changes-between-draws` | One mesh is drawn, changed and drawn again five times in one frame. Each drawing shows the mesh of that moment: whole, only its right half, one color of the texture, yellow, one triangle. |
| `change-in-the-next-frame` | The triangle comes back. After its corners move by 5 units, `cull = true` keeps the copy that is now in the view. |
| `changed-many-times` | A mesh of 1.2 MB is changed and drawn 50 times in each of six frames, and every second frame is canceled. The last state shows. The process does not keep the old states, so the last four frames add less memory than the states of one. |
| `refused-changes` | Thirteen refused changes leave the mesh as it was. |
| `vertex-colors` | One red and one green triangle, multiplied by the material, a tint and a texture. The mesh has `anim_normals` without `normals`, and changing them keeps the colors. |
| `transparency` | Alpha 128 in the material, in the texture, in the vertex colors and in one tint mixes with white and with the background. Alpha 0 shows nothing. |
| `render-textures` | A view in a target shows the panel, a transparent square and a lime one. On a mesh in the window the target looks the same, also repeated twice in each direction. While the target is active, a material that shows it cannot be released and keeps its other texture. |

## Who frees what

The fixture goes through [the table in the guide](../../modules/mrknlib/3d.md#who-frees-what)
with real meshes: one mesh in two models, copies of released values, a mesh copied
before the upload, a material released before its model, a mesh of the program in the
list of a model, and everything after `close_window`, also if no window was ever open. Each release works once. It runs
all of this a second time under the memory debugger of Jai's `Basic` module. That stops
the program at a second `free` and reports every array that was not freed.

## Check that the scenes catch mistakes

In a disposable copy of `modules` and `shaders`, make one of these changes at a time.

| Change | What fails |
| --- | --- |
| Let the list of pending copies overflow | `many-new-meshes` |
| Leave out the color of the material | `hand-made` |
| Take the tint at the number of the drawn copy instead of the listed one | `copies-in-view` |
| Always draw all indices of the mesh | `copied-values` |
| Ignore the last row of the matrix | `copied-values` |
| Never read the smaller levels of a texture | `smaller-levels` |
| Change a mesh in place although it waits to be drawn | `changes-between-draws` |
| Keep the old bounds after a change | `change-in-the-next-frame` |
| Keep the old transparency after a change, or ignore the alpha of the material, the texture, the vertices or a tint | `transparency` |
| Leave out the colors of the vertices, also only in the shader | `changes-between-draws` |
| Lose the places of the arrays when a waiting mesh is copied | `changes-between-draws` |
| Read the lists of `draw_mesh_instanced` after the call | `copies` |
| Use one wrap mode in the shader, for all pipelines or for all samplers | `repeating` |
| Destroy a released mesh although it waits to be drawn | `end_drawing` returns an error |
| Never let go of the old states of a changed mesh | The memory check of `changed-many-times` |
| Accept a render texture that is drawn into itself, an unloaded material, a mesh without a number, an index past the last vertex or a texture coordinate that is not a number | The call that must be refused returns `true` |
| Leave the textures of an unloaded material, or the mesh of an unloaded model | The checks of the owners |
| Release the mesh that is in the list of the model now | The checks of the owners |
| Accept a part of a list of animations | The checks of the owners |
| Mix two levels with `.BILINEAR` | `smaller-levels` |
| Read a list of tints before its check, or a change with a negative count | The program ends |
| Forget the lists of a model or the record of a mesh | The memory debugger reports arrays that were never released |
| Keep the records after `close_window` | The release after `close_window` returns `true` |
| On Direct3D 12 read only the first level with `.TRILINEAR` | `smaller-levels` |
| On Direct3D 12 judge a changed texture by its first level | `pictures-after-an-update` |
