# Windows shaders

Run the [shader build](../tools/build-shaders.ps1) in place from your project.
It reads the library's HLSL and writes to `build` under your current directory.
Omit `-Backend` for Vulkan. Use `-OutputDirectory` to choose the root that
will contain `shaders` or `dxil`. Use the executable's directory when updating
an existing package. For a complete executable, use the
[standalone build](../README.md#build-a-relocatable-jai-project).

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend vulkan
if ($LASTEXITCODE) { throw 'SPIR-V build failed' }
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12
if ($LASTEXITCODE) { throw 'DXIL build failed' }
```

The build tests DXC by compiling a small shader to the selected format.
It searches `VULKAN_SDK\Bin` when set, then `PATH`. It reports the compiler
path, version, arguments and included files. Both formats use `-E main -Vi`.
Rebuild after changing any source, include, effect or compiler.

- Vulkan adds `-spirv -fspv-target-env=vulkan1.0` and checks each module
  with `spirv-val --target-env vulkan1.0`. It writes the files below to
  `build\shaders`. The tested Windows x64 setup uses DXC 1.10.0.5607
  from Vulkan SDK 1.4.370.0.
- Direct3D 12 adds `-WX` and uses DXC's DXIL validation. The build checks
  that `dxc -dumpbin` can read each module. It writes the same modules
  with `.dxil` extensions to `build\dxil`. DXC 1.8.2502.11 from
  the Windows SDK and DXC 1.10.0.5607 both passed. This build needs no
  Vulkan tools. Both renderers load shaders on demand and can
  clear the window without them.

`-WX` rejects Vulkan attributes in a DXIL build. Guard them with `__spirv__`.

Both mesh vertex stages include [mesh.hlsli](mesh.hlsli) for the same projection and
output signature. The shape and sprite fragments include [effect.hlsli](effect.hlsli).
The sprite and mesh fragments include [texture.hlsli](texture.hlsli).
[sampling.hlsli](sampling.hlsli) applies the filter and wrap mode of a texture to
sprites. Meshes on Vulkan share its wrap modes. The build checks all nine ordinary
modules before publishing them in the selected output folder. It then builds the
lighting pair, the smooth filtering pair, the four modules for vertex colors and the two
effect modules. It checks each set before publishing it. Rectangles, lines and circles
share the `rectangle` stages. The table lists the SPIR-V names.

| Stage | Source | Profile | Module |
| --- | --- | --- | --- |
| Vertex | [rectangle.vert.hlsl](rectangle.vert.hlsl) | `-T vs_6_0` | `rectangle.vert.spv` |
| Fragment | [rectangle.frag.hlsl](rectangle.frag.hlsl) | `-T ps_6_0` | `rectangle.frag.spv` |
| Vertex | [sprite.vert.hlsl](sprite.vert.hlsl) | `-T vs_6_0` | `sprite.vert.spv` |
| Fragment | [sprite.frag.hlsl](sprite.frag.hlsl) | `-T ps_6_0` | `sprite.frag.spv` |
| Vertex | [triangle.vert.hlsl](triangle.vert.hlsl) | `-T vs_6_0` | `triangle.vert.spv` |
| Fragment | [triangle.frag.hlsl](triangle.frag.hlsl) | `-T ps_6_0` | `triangle.frag.spv` |
| Vertex | [mesh.vert.hlsl](mesh.vert.hlsl) | `-T vs_6_0` | `mesh.vert.spv` |
| Instanced vertex | [instances.vert.hlsl](instances.vert.hlsl) | `-T vs_6_0` | `instances.vert.spv` |
| Fragment | [mesh.frag.hlsl](mesh.frag.hlsl) | `-T ps_6_0` | `mesh.frag.spv` |
| Lit vertex | [lit_mesh.vert.hlsl](lit_mesh.vert.hlsl) | `-T vs_6_0` | `lit_mesh.vert.spv` |
| Lit fragment | [lit_mesh.frag.hlsl](lit_mesh.frag.hlsl) | `-T ps_6_0` | `lit_mesh.frag.spv` |
| Filtered fragment | [mesh.filtered.frag.hlsl](mesh.filtered.frag.hlsl) | `-T ps_6_0` | `mesh.filtered.frag.spv` |
| Filtered lit fragment | [lit_mesh.filtered.frag.hlsl](lit_mesh.filtered.frag.hlsl) | `-T ps_6_0` | `lit_mesh.filtered.frag.spv` |
| Colored vertex | [colored_mesh.vert.hlsl](colored_mesh.vert.hlsl) | `-T vs_6_0` | `colored_mesh.vert.spv` |
| Colored instanced vertex | [colored_instances.vert.hlsl](colored_instances.vert.hlsl) | `-T vs_6_0` | `colored_instances.vert.spv` |
| Colored fragment | [colored_mesh.frag.hlsl](colored_mesh.frag.hlsl) | `-T ps_6_0` | `colored_mesh.frag.spv` |
| Filtered colored fragment | [colored_mesh.filtered.frag.hlsl](colored_mesh.filtered.frag.hlsl) | `-T ps_6_0` | `colored_mesh.filtered.frag.spv` |
| Solid effect | [rectangle.frag.hlsl](rectangle.frag.hlsl) | `-T ps_6_0` | `rectangle.effect.frag.spv` |
| Sprite effect | [sprite.frag.hlsl](sprite.frag.hlsl) | `-T ps_6_0` | `sprite.effect.frag.spv` |

## Package files

A shader package holds nineteen modules and five manifests for one backend.
Vulkan reads `.spv` files from `shaders`. Direct3D 12 reads `.dxil` files
from `dxil`. Each manifest holds one 32-byte binary SHA-256 digest per module,
in the order below. If you write your own packer, copy every file in the
folder to the same folder beside the executable and keep the file names.

| Manifest | Modules in digest order | Used by |
| --- | --- | --- |
| `defaults.sha256` | `rectangle.vert`, `rectangle.frag`, `sprite.vert`, `sprite.frag`, `triangle.vert`, `triangle.frag`, `mesh.vert`, `instances.vert`, `mesh.frag` | Shapes, sprites, text, triangles and unlit meshes |
| `lighting.sha256` | `lit_mesh.vert`, `lit_mesh.frag` | Directional lighting |
| `filtering.sha256` | `mesh.filtered.frag`, `lit_mesh.filtered.frag` | Smooth mesh filtering |
| `vertex-colors.sha256` | `colored_mesh.vert`, `colored_instances.vert`, `colored_mesh.frag`, `colored_mesh.filtered.frag` | Meshes with colors on the vertices, on Vulkan |
| `effects.sha256` | `rectangle.effect.frag`, `sprite.effect.frag` | Effect scopes |

Each mesh draw loads one vertex module and one fragment module. This table
lists them under the manifest that verifies them. A smooth draw uses another filter
than `.POINT`, or a texture with smaller levels.

| Mesh draw | `defaults.sha256` | `lighting.sha256` | `filtering.sha256` |
| --- | --- | --- | --- |
| Nearest unlit | `mesh.vert`, `mesh.frag` | None | None |
| Smooth unlit | `mesh.vert` | None | `mesh.filtered.frag` |
| Nearest lit | None | `lit_mesh.vert`, `lit_mesh.frag` | None |
| Smooth lit | None | `lit_mesh.vert` | `lit_mesh.filtered.frag` |

Unlit instance draws load `instances.vert` instead of `mesh.vert`. A mesh with colors on
its vertices loads the module with the same name and `colored_` in front, checked by
`vertex-colors.sha256`. The renderer
checks each loaded module against its own digest and ignores the modules that
the draw does not load. It rejects a manifest that does not have its full length.

To build a package from another project, run the script by its full path.
A relative `-OutputDirectory` starts at your working directory. This example
writes `dist\dxil`.

```powershell
$library = 'C:\src\mrknlib'
powershell.exe -NoProfile -File "$library\tools\build-shaders.ps1" -Backend d3d12 -OutputDirectory dist
if ($LASTEXITCODE) { throw 'Shader build failed' }
```

## DXIL stage bindings

The 2D vertex outputs and pixel inputs use registers 0 through 3 for
`SV_Position`, `COLOR0`, `TEXCOORD0` and `TEXCOORD1`. The rectangle vertex
shader reads the drawable width and height as two unsigned integers
at `b0`. Both effect pixel shaders read the four parameters at `b0`.
The rectangle pixel shader runs once for each sample, so that circles get
smooth edges with `.MSAA_4X_HINT`. `SV_Position` stays at the middle of the
pixel in DXIL, so the shader adds the place of the sample.
The sprite and mesh pixel shaders use `t0` for the texture and `b1`
for four unsigned integers: how the texture stores its alpha, its filter,
its wrap mode and whether it has smaller levels. The filtered mesh pixel
shaders also declare a sampler at `s0`. The [mesh vertex stages](#indexed-meshes)
share their output signature.

The lit vertex shader has no constant buffer. It reads `POSITION`, `TEXCOORD0`,
`INSTANCE0` through `INSTANCE3`, `COLOR0`, `NORMAL0` and `INSTANCE4` through
`INSTANCE7` at input registers 0 through 11. The lit vertex outputs and pixel
inputs use registers 0 through 4 for `SV_Position`, `TEXCOORD0`, `COLOR0`,
`NORMAL0` and `TEXCOORD1`. Keep `SV_Position` first in the pixel inputs.
Without it, the other inputs move down one register and no longer match
the vertex outputs.

Direct3D 12 shares a root signature across all pipelines. Parameter 0
holds up to twenty 32-bit vertex constants at `b0`. Solid shapes use the
first two for the drawable size. Single meshes use all twenty for the
transform and tint. Parameter 1 holds the four effect constants at
pixel `b0`. Parameter 2 holds the four texture constants at pixel `b1`.
Parameter 3 selects a single shader resource view at `t0`. The renderer
binds the image before a sprite or mesh batch when it differs from the
batch before. Parameter 4 selects one
of twelve samplers at pixel `s0`, one for each filter with and without
smaller levels. They clamp to the image edge. Only the filtered mesh
shaders use them. The other shaders use `Texture2D.Load`.

Each backend writes `defaults.sha256` in its shader directory with nine
32-byte binary SHA-256 digests in the ordinary module order above.
Before creating a pipeline, either renderer checks its ordinary shader
files against those digests. If a file is missing, damaged or swapped,
rebuild for the selected backend in the executable directory, then reopen the renderer.

## Directional mesh lighting

In SPIR-V, the pair reads positions and UVs at locations 0 and 1 and
object-space normals at location 7. The 132-byte instance record supplies
four clip columns and tint at locations 2 through 6, three world-space
normal transform columns at locations 8 through 10 and the scaled light
direction and ambient at location 11. Scalar lighting also uses one
instance record. The ordinary lit stages use the same descriptor
bindings as unlit drawing and no push constants. The fragment input
uses perspective interpolation for the UV and normal, and flat values
for tint and light. The fragment variants share [the texel lookup](mesh_texture.hlsli).
DXC numbers the locations in declaration order, so keep that order in the HLSL.

Direct3D 12 reads the same records. Input slot 0 has a 32-byte stride
with `POSITION`, `TEXCOORD0` and `NORMAL0` at bytes 0, 12 and 20. Slot 1
advances by 132 bytes per instance.

| Input | Byte offset | Direct3D 12 format | Value |
| --- | --- | --- | --- |
| `INSTANCE0` to `INSTANCE3` | 0, 16, 32, 48 | `DXGI_FORMAT_R32G32B32A32_FLOAT` | Clip columns |
| `COLOR0` | 64 | `DXGI_FORMAT_R32G32B32A32_FLOAT` | Tint |
| `INSTANCE4` to `INSTANCE6` | 80, 92, 104 | `DXGI_FORMAT_R32G32B32_FLOAT` | Normal transform columns |
| `INSTANCE7` | 116 | `DXGI_FORMAT_R32G32B32A32_FLOAT` | Scaled light direction and ambient |

The upload buffer holds lit records after the unlit instances. The lit
pixel shader uses `t0` and `b1` like the unlit mesh pixel shader.

Each build writes `lighting.sha256` with the vertex and fragment digests in
that order. A nearest lit draw loads and checks both modules. A smooth lit
draw loads `lit_mesh.filtered.frag` instead of `lit_mesh.frag`.
[Package files](#package-files) lists the modules for each draw.
Nearest unlit draws can still use packages with only the original ordinary
and effect sets. See the [lighting contract](../modules/mrknlib/lighting.md).

## Smooth mesh filtering

The filtered fragments sample with implicit LOD. On Direct3D 12 and for lit meshes they
clamp to the image edge. They use the existing vertex modules and varying locations, and
convert target alpha like the ordinary fragments.

Vulkan binds the ordinary sampled image at set 0, binding 0 and a sampler
at set 1, binding 0. There is one sampler for each filter and wrap mode, with smaller
levels and without, made when a draw first needs it. For `.MIRROR_CLAMP` the
fragment mirrors the UV and the sampler clamps. Direct3D 12 has one sampler for
each filter, with smaller levels and without. The view at `t0` contains every level.

`filtering.sha256` contains two binary SHA-256 digests in the order
`mesh.filtered.frag`, then `lit_mesh.filtered.frag`. A smooth draw loads
one of these modules instead of `mesh.frag` or `lit_mesh.frag`. Its vertex
module comes from the [ordinary or lighting set](#package-files).
Rebuild old packages to use smooth draws.
See [the texture on a mesh](../modules/mrknlib/3d.md#the-texture-on-a-mesh).

## Custom color effect

Direct3D 12 has no [own shaders](../modules/mrknlib/shaders.md) yet. This effect is the way to
change colors there. It also works on Vulkan, where own shaders can do more. Draw between
`begin_effect(parameters)` and `end_effect()` from `mrknlib/effects`.

One build selects one HLSL function for both shapes and sprites.
The default [tint](tint.hlsl) multiplies all four color channels by
the corresponding parameters. This alternative swaps red and blue
before multiplying.

```hlsl
float4 effect(float4 color, float4 parameters) {
    return color.bgra * parameters;
}
```

Save the function in a standalone UTF-8 file, such as `swap colors.hlsl`.
Close the renderer before rebuilding. Run this command from the project
root, then restart your program.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Effect 'swap colors.hlsl'
if ($LASTEXITCODE) { throw 'Effect build failed' }
```

Add `-Backend d3d12` for Direct3D 12. Omit `-Effect` to restore tint.
Relative paths start at the caller's working directory. The build
prints the selected source path.

- `color` is straight RGBA in the range 0 to 1. For shapes it is the
  covered pixel's color. For sprites it is the selected texel multiplied
  by the sprite tint.
- `parameters` contains the four finite 32-bit floats from `begin_effect`,
  in order. Vulkan supplies 16 bytes of fragment push constants
  at offset 0. The function returns straight RGBA for source-over
  blending. Keep each output channel in the range 0 to 1.
- Use the signature above and 32-bit math. Leave global variables,
  texture bindings, constant buffers, and entry points to the library.
  The file cannot contain `#`, including preprocessor directives.
  The effect shares the ordinary vertex stage and sprite binding.

For both effects the build snapshots the selected file once in the output
folder and uses `-D MRKN_EFFECT -I <output> -WX`. The Vulkan build adds
`-fspv-preserve-bindings`. It checks DXC's `-Fc` disassembly for extra
descriptors, extensions, and capabilities beyond `Shader`. The sprite effect
also needs `ImageQuery` for the size of the texture. DXC rejects
duplicate push constants. The DXIL build checks the resource table in
`dxc -dumpbin` for unexpected bindings. Unused bindings can disappear
when the compiler optimizes the effect.
The compiler and build diagnostics identify the source, signature,
or binding to correct. A failed ordinary build leaves no usable set.
A failed effect build returns a nonzero exit code, removes both effect
modules and keeps the ordinary, lighting and filtering modules usable.

Both renderers load each pipeline on first use. They check each effect
module against `effects.sha256`, two 32-byte binary SHA-256 digests in
solid then sprite order. This detects accidental changes or swapped
files. Use only trusted output from one build and keep the files fixed
while the renderer is open. A missing or mismatched effect file causes
`end_frame` to report the path. The next frame can draw without effects.

## 3D triangles

Triangles use Vulkan binding 1 or Direct3D 12 input slot 0 with a
20-byte stride. Vulkan location 0 holds a homogeneous clip position
(`VK_FORMAT_R32G32B32A32_SFLOAT`) at
offset 0. Location 1 holds RGBA (`VK_FORMAT_R8G8B8A8_UNORM`) at
offset 16. Direct3D 12 uses `POSITION` and `COLOR0` at the same offsets.
The fragment shader writes the flat color from location 0 to attachment
0. Its HLSL signature includes `SV_Position` before `COLOR0` so the DXIL
stages agree on register 1 for the color. DXC omits the unused position
from the SPIR-V fragment inputs.

Vulkan mixes the color by alpha or by the blend mode. Direct3D 12 blends
nothing here and only takes opaque colors. A line is two such triangles, one
pixel wide.

The camera already inverts Y for Vulkan's positive viewport height.
The DXIL vertex shaders negate clip Y for triangles and meshes to keep
the same window coordinates. Both renderers clip depth to
`0 <= Z <= W` before the perspective divide.
Counterclockwise triangles face the viewer. The pipeline culls back faces.

The first 3D drawing of a frame clears the depth of the window to 1. So does the
first one after `clear_background`. All views in between share the depth. A
smaller or equal depth passes and writes its value. A fragment at depth 1 passes on
a clear pixel.
Vulkan tries `D32_SFLOAT`, `X8_D24_UNORM_PACK32`, then `D16_UNORM`
for the current window size. Direct3D 12 uses `DXGI_FORMAT_D32_FLOAT`
and keeps the depth image in `DEPTH_WRITE` until the window buffers
are released. The next 2D batch draws without depth testing.

On Vulkan a render texture gets a depth image of the same format with its first 3D
view. It keeps its values between frames and rests in
`SHADER_READ_ONLY_OPTIMAL`, so that `target.depth` can be drawn like a texture.

## Indexed meshes

Each mesh uses one buffer for vertices and 32-bit unsigned indices.
Vulkan binding 2 reads a 20-byte stride. Location 0 holds XYZ at byte 0
(`VK_FORMAT_R32G32B32_SFLOAT`). Location 1 holds UV at byte 12
(`VK_FORMAT_R32G32_SFLOAT`). Direct3D 12 reads `POSITION` and `TEXCOORD0`
from input slot 0 at the same offsets. The index list starts right after
the last vertex, or after the extra arrays. Each group of three indices forms one triangle.
Meshes share the winding, depth test and depth buffer of the other
triangles in the same 3D view.

For `draw_mesh`, the Vulkan vertex stage reads 80 bytes of push constants
starting at byte 16.
The first four `float4` values are the columns of the transform from
mesh space to clip space. The shader multiplies this matrix by
`(x, y, z, 1)`. The fifth value is the normalized RGBA tint.
This leaves bytes 0 through 15 available for 2D effects.

For `draw_mesh_instanced`, Vulkan binding 3 or Direct3D 12 input slot 1
supplies the same five vectors once per instance. Vulkan locations 2
through 6 each read one
`VK_FORMAT_R32G32B32A32_SFLOAT` at byte offsets 0, 16, 32, 48 and 64.
The stride is 80 bytes. Mesh vertices keep their original binding.
Both vertex stages use the same mesh fragment shader.

The colors of the vertices are four bytes each and follow the 20-byte vertices in the
same buffer. Vulkan reads them at binding 4 as `VK_FORMAT_R8G8B8A8_UNORM`, at location 2
or, with instances, 7. They multiply the tint. A mesh without colors does not use the
binding and keeps its shaders. All extra arrays of a mesh are stored between the
vertices and the indices. No shader reads the others yet.

The frame's upload buffer holds the instance data after the 2D vertices
and 3D triangles. The renderer waits for the previous frame's fences
before reusing or replacing this buffer. Each bulk call records one
indexed draw per group of up to 1,024 instances in input order. This
internal limit gives the [benchmark](../verification/scenarios/benchmark.md)
a repeatable split. Each renderer advances the instance buffer offset
by the number of bytes consumed and starts each group at instance zero. A split
keeps the current depth buffer.

In Vulkan, location 0 between stages carries perspective-correct UV. Location 1
carries the flat tint. UV ranges from (0, 0) at the top left to (1, 1)
at the bottom right. Multiply UV by the image dimensions and round down to select one
texel. When every UV of the mesh lies between 0 and 1, the fragment clamps to the first
and last texels. Otherwise it follows the wrap mode of the texture. The fragment
stage reads mip 0 at set 0, binding 0. It converts render targets to
straight RGB as for sprites and multiplies RGBA by the tint. The pipeline blends inside
`begin_blend_mode` and whenever the material, the texture, the vertex colors or a tint
can be transparent.

In DXIL, the vertex output and pixel input use registers 0, 1 and 2
for `SV_Position`, `TEXCOORD0` and `COLOR0`, respectively. The same five
vectors start at byte 0 of `b0` for a single draw. The instanced vertex
shader takes `INSTANCE0` through `INSTANCE3` and `COLOR0` at input
registers 2 through 6. The pixel shader reads `t0` and the
[texture constants](#dxil-stage-bindings) at `b1`.
The [instance checks](../verification/scenarios/instances.md) compare
the rendered transforms, colors and draw order.

## Vertex input

Both 2D pipelines use binding 0 with a 36-byte stride per vertex.
Rectangles and lines set locations 2 and 3 to zero.

| Location | Byte offset | Vulkan format | Solid shape | Sprite |
| --- | --- | --- | --- | --- |
| 0 | 0 | `VK_FORMAT_R32G32_SFLOAT` | Clip-space X and Y | Clip-space X and Y |
| 1 | 8 | `VK_FORMAT_R8G8B8A8_UNORM` | Straight RGBA | Straight RGBA tint |
| 2 | 12 | `VK_FORMAT_R32G32_SFLOAT` | Logical width and height for circles | Source edge in texels, X and Y |
| 3 | 20 | `VK_FORMAT_R32G32B32A32_SFLOAT` | Circle center X and Y, outer radius, inner radius | Inclusive first and last texel, X and Y for each |

The shared 2D data maps the top left to `(-1, -1)` and the bottom right
to `(1, 1)`. Vulkan uses these coordinates with a positive viewport height.
The DXIL vertex shaders negate Y, so the top left becomes `(-1, 1)`.
Both renderers set Z to 0 and W to 1. Clip depth runs from 0 to W.
An axis-aligned quad uses two clockwise triangles in this order.

1. Top left, top right, bottom right.
2. Top left, bottom right, bottom left.

## Circle coverage

The solid vertex shader takes the drawable width and height as unsigned
integers. Vulkan sets specialization constants 0 and 1 when creating the
pipeline for a swapchain extent. Direct3D 12 supplies the dimensions
at vertex `b0` for each window batch of shapes.
The shader divides each logical dimension
by its drawable dimension. Equal dimensions give exactly 1, so reciprocal
rounding cannot shift a pixel center across a circle edge at that scale.
For render targets the constants keep their default value of zero.
The shader uses one unit per pixel at every target size.

Between stages, location 1 carries logical units per pixel. Location 2
carries the circle center and radii in logical units. Both values stay
constant across the quad. A positive outer radius selects the circle test.
The fragment shader maps the pixel center from `SV_Position` to logical
units and compares its squared distance to the squared radii. Before
squaring, it scales radii and offsets together by `1e-20` for outer
radii above `1e18` and by `1e20` for outer radii below `1e-18`.
This keeps the square of a normal 32-bit radius in range.

Samples on the inner edge count. Samples on the outer edge do not.
A zero inner radius fills the circle. Discarded fragments leave earlier
draws untouched. These tests use 32-bit floats and one sample per pixel.

## Color and bindings

Each 2D vertex carries the same straight RGBA color or sprite tint.
Vertex fetch divides each byte by 255. Both vertex shaders pass that
value to the fragment shader at location 0. Outside an effect scope,
solid shapes write it directly to color attachment 0 for each covered pixel.

Sprites read an RGBA8 UNORM image at set 0, binding 0 (`t0`). Texel
coordinates increase right and down from the top left. Location 1
carries the interpolated source position between the outer edges of
the selected region. Location 2 carries its fixed texel bounds. For
example, a 2 by 3 region starting at (4, 5) spans edges (4, 5) to
(6, 8). Its last texel is (5, 7).

The fragment shader clamps the position to those bounds and truncates
it to a nonnegative integer pair. This selects the nearest texel center
and keeps samples inside the region at rotated edges. `Texture2D.Load`
reads that one texel at mip level 0 without a sampler. The shader
multiplies all four channels by the tint before blending. Both
pipelines use a UNORM attachment without color space conversion.

A region outside the image can start at a negative texel. SPIR-V defines neither the
remainder of a negative number nor an integer made from a float beyond its range. The wrap
modes therefore divide unsigned numbers only, and the renderer keeps the bounds within
2^30 texels.

Alpha 255 is opaque. For source-over blending, the pipeline uses source
alpha and one minus source alpha for RGB. For alpha it uses one and
one minus source alpha. Both operations add the weighted values.

Render targets store premultiplied RGBA8. A clear multiplies each RGB
channel by alpha, so a transparent clear stores transparent black.
When a sprite samples a target, the renderer passes 1 in Vulkan
specialization constant 0 or in the first number at `b1` in Direct3D 12.
The shader divides RGB by nonzero alpha and clamps the result to the
range 0 to 1 before tint and effects.
The 8-bit storage can lose color precision at low alpha. Uploaded textures
use straight RGBA and the constant stays at zero.

The solid shaders use no descriptors. The CPU transforms the quad corners.
