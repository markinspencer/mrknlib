# Verify shaders on meshes and light on Windows

This checks in a real window what a shader in `Material.shader` gets and draws, for single
meshes, copies and models. It also compares light with its formula. The
[own shader checks](own-shaders.md) cover shaders for shapes and the calls that load them.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/mesh-shaders/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_LAYER_SYNCVAL_SHADER_ACCESSES_HEURISTIC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/$($run.Name)-mesh-shaders-$backend"
    & .\tools\build-project.ps1 -Source verification\fixtures\mesh_shaders.jai -Backend $backend -OutputDirectory $package
    & "$package/mesh_shaders.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|matched$|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
}
```

On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.

Expect 51 matches and `PASS shaders on meshes` for each renderer.
On Vulkan, check that `VK_LAYER_KHRONOS_validation` loaded and reported no errors or warnings. The
[fixture](../fixtures/mesh_shaders.jai) runs everything three times: at 400 by 200, after a
resize to 420 by 240, and at 400 by 200 in a second window. Everything in magenta must stay
hidden.

## Pictures

These are compared pixel by pixel with zero tolerance. The shader `swap` exchanges red and
blue. RGB (200, 100, 50) becomes (50, 100, 200).

| Picture | Expected result |
| --- | --- |
| `updates-after-release` | Run this scene first with a newly uploaded square. Shrink it, release a different mesh and restore the square between two draws. The queued square stays 25 pixels wide and the next is 100 pixels wide. Two other green squares stay 20 pixels wide. A mesh with no ID is refused. |
| `inputs` | Each column shows one input as a color. The first row is a mesh with every array. The second row has only positions and shows the [values of missing arrays](../../modules/mrknlib/shaders.md#meshes-and-models). The third row has normals and bone numbers only. In the last row both were changed in the same frame. |
| `tangents-after-the-upload` | A mesh without tangents shows (1, 0, 0). After `gen_mesh_tangents` it shows (0, -1, 0), which is black, and still has its normals and colors. After a second call with other texture coordinates it shows (0, 1, 0). |
| `matrices` | `matModel`, `matView` and `matProjection` place a point as `mvp` does. A normal (0.6, 0.8, 0) on a mesh 40 wide and 20 high leans to (0.35, 0.94, 0). It leans the same way in a shader that calls the matrix `tilt` and names it in `locs`. The first two squares show again in a render texture. A second view in the same frame shows a mesh from behind. |
| `colors-and-maps` | `colDiffuse` and the name in `locs[.COLOR_SPECULAR]` hold the colors of the material. Each of the ten maps after `.DIFFUSE` reaches the sampler that `locs` names. A texture from `set_shader_value_texture` stays until a map replaces it. |
| `elements-of-lists` | `locs` names `palette[0]` and `palette[1]` for the two colors of the material, and `transforms[1]` for the matrix of the draw call. Red and green stand side by side. `transforms[0]` keeps its own matrix, which moves the blue square by 40 pixels. |
| `shader-mode-and-material` | `begin_shader_mode` changes cubes but no meshes. A shader in a material changes its mesh but no cubes. Depth, blending and the scissor rectangle work as without a shader. |
| `released`, `after-released` | A mesh, its texture and its shader are released while the drawing waits. The square still shows. A shader that was taken out of the material first stays loaded. The old mesh and the old texture cannot be drawn or released again, and a new mesh with a new texture draws in the same frame. |
| `copies` | 2,000 copies show their number `gl_InstanceID` on the left and their tint on the right. The right ones are drawn 5,000 pixels outside the view, and the shader moves them back. The upper half is drawn with `cull = true` and the lower half without it. Changing the lists after a call changes nothing. |
| `neighbors` | In the first row the third square is clipped to half its width and the fifth has only the lower right triangle. The next two rows sample the same two texels through a material map and through the fallback texture. Each row starts red, purple, blue. The fallback then changes from green to red. The fourth row has six green squares in groups of two, two, one and one. The last row shows two green render textures. |
| `numbers-of-vertices` | `gl_VertexID` counts from 0 in each mesh and in each copy, also after a shape with a shader. |
| `models` | A model with two materials, a model turned by 90 degrees, and a tint. A model with an unloaded shader or texture in its second material draws nothing, also not its first mesh. An unloaded shader in `begin_shader_mode` does not matter for models. |
| `refused` | Refused draws leave the squares before and after them alone. |
| `after-canceled` | Nothing from two discarded frames shows. |
| `bones` | A square whose upper bone turned by 90 degrees and moved shows the same place and normal twice: moved by the shader through `boneMatrices`, and by `update_model_animation` for a shader that does not read them. |
| `bones-after-a-refused-model` | A model whose second mesh is refused does not change the pose of the next mesh with the same shader. A model with 0 triangles does not change the drawing before it. After a drawn model with two shaders the next mesh has its pose with either of them. |

In `neighbors`, the two texels are red and blue at intensity 200. With repeat, the sample at
`(1.125, 0.5)` wraps to a quarter of a texel from the left edge. Point filtering selects red.
Bilinear filtering mixes three parts red with one part blue, giving (150, 0, 50). With clamp,
the same sample sees only the rightmost texel.

`filters-of-one-texture` may differ by 3 of 255. One texture with three levels changes its filter
between the draws of one frame. Each panel reads it at a level of detail of 1.25 and a quarter of
the way between the two columns of level 1. Magenta in level 0 must not show.

| Filter | Expected RGB |
| --- | --- |
| `.POINT`, first and last panel | (0, 0, 240), one texel of level 1 |
| `.BILINEAR` | (0, 0, 180), blended inside level 1 |
| `.TRILINEAR` | (60, 0, 135), a quarter of the way from there to level 2 |

## Light

`light` uses [raylib's shader](../../assets/shaders/README.md) with three lamps that shine and
one that is off. The fixture works out the color of 26 places from the formula, with
64-bit numbers:

- 12 places on a square that faces the camera, 9 on one that is turned by 0.7 radians. The
  largest allowed difference is 1 of 255.
- 5 places on a ball with 64 rings. The largest allowed difference is 3, because its faces
  are flat.

`outward` shows the eleven generated shapes from six sides. Every visible pixel must be
green. It turns magenta where a normal clearly points away from the camera.

## Refused calls

Each of these returns its documented error and draws nothing: an unloaded shader, an unloaded
texture, an empty render texture or the active one in a map that the shader reads, a
transform that is not finite, also as the second of two, tints for a shader without
`instanceTint` or whose picture does not depend on it, and another number of tints than
transforms. An unloaded texture in the second map is no error if the shader does not read it.

## Check that the fixture catches mistakes

In a disposable copy of the project, make one of these changes at a time.

| Change | What fails |
| --- | --- |
| Give missing normals or tangents the value 0, or read bone numbers as fractions | `inputs` |
| Do not send new tangents, or lose the other arrays when they arrive | `tangents-after-the-upload` |
| Leave out the transpose or the inverse in `matNormal`, or the model in `mvp` | `matrices`, `inputs` |
| Compute the normal matrix only for shaders that call it `matNormal` | `matrices` |
| Shift the maps by one place, or leave out the second color | `colors-and-maps` |
| Write a color or a matrix into the first element of its list | `elements-of-lists` |
| Give meshes the shader of `begin_shader_mode` | `shader-mode-and-material` |
| Let `unload_material` keep the shader | The check after `released` |
| Leave out the tints, start them again after 1,024 copies or skip copies outside the view | `copies` |
| Reuse the previous scissor, triangle count or render texture | `neighbors` row 1 or 5 |
| Reuse a texture filter, wrap mode or fallback texture | `neighbors` row 2 or 3 |
| Reuse a group of instances, even with just one copy | `neighbors` row 4 |
| Draw a texture with the filter of the draw before | `filters-of-one-texture` |
| Keep the meshes that were drawn before the refused one | `models` |
| Give the bone matrices by rows, or move the vertices twice | `bones` |
| Give the shader the bone matrices before the model is accepted, or not keep them after it | `bones-after-a-refused-model` |
| Give them to the drawing before a model with 0 triangles | `bones-after-a-refused-model` |
| Take tints that the picture does not depend on | The check before `refused` |
| Change the shine from 16 to 15, let a lamp that is off shine, or turn normals with `matModel` | `light` |
| Swap two corners in the normals of the ball | `light`, `outward` |

These changes in `modules/mrknlib/d3d12` fail on Direct3D 12:

| Change | What fails |
| --- | --- |
| Start `gl_VertexID` of a mesh behind the vertices of the shapes | `numbers-of-vertices` pixel (40, 10) |
| Start every group of copies at the first copy of the frame | `copies` pixel (0, 5) |
| Step to the next copy at each vertex | The copy in a render texture that is read before the frame ends |
| Use one pipeline for meshes with different arrays | `inputs` and warning 202 of the debug layer |
| Give missing normals the value 0 | `inputs` pixel (30, 30) |
| Show the back faces | `mesh 9 has a normal that points inward` |
| Fill the triangles of `draw_model_wires` | `models` pixel (201, 11) |

## Check the example

Build and run the [lights example](../../README.md#light-a-scene) for each renderer.

1. Four lamps shine on a floor, a cube and a dancing figure. The camera moves around them.
2. Press **Y**, **R**, **G** and **B**. Each key turns one lamp off, which then shows as a
   wire ball. With all lamps off the scene is almost black.
3. Turn only the yellow lamp on. The faces of the figure towards the lamp are yellow, also
   while it dances. The faces away from it stay dark.
