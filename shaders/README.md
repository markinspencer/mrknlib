# Vulkan shape and sprite shaders

The [shader build](../tools/build-shaders.ps1) tests DXC by compiling a small
HLSL shader to SPIR-V. It checks the Vulkan SDK `Bin` folder first, then
`PATH`. The build reports the selected compiler and version. The tested
Windows x64 setup uses DXC 1.10.0.5607 from Vulkan SDK 1.4.370.0.

Each stage depends only on its HLSL file. All stages use
`-spirv -fspv-target-env=vulkan1.0 -E main`. The build runs
`spirv-val --target-env vulkan1.0` on all four modules before publishing
any file in `build\shaders`. The renderer loads each pair on its first use.
Rectangles, lines, and circles share the `rectangle` pair. Rebuild both
stages after updating the shaders. Older modules fill the entire quad
for a circle.

| Stage | Source | Profile | Module |
| --- | --- | --- | --- |
| Vertex | [rectangle.vert.hlsl](rectangle.vert.hlsl) | `-T vs_6_0` | `rectangle.vert.spv` |
| Fragment | [rectangle.frag.hlsl](rectangle.frag.hlsl) | `-T ps_6_0` | `rectangle.frag.spv` |
| Vertex | [sprite.vert.hlsl](sprite.vert.hlsl) | `-T vs_6_0` | `sprite.vert.spv` |
| Fragment | [sprite.frag.hlsl](sprite.frag.hlsl) | `-T ps_6_0` | `sprite.frag.spv` |

## Vertex input

Both pipelines use binding 0 with a 36-byte stride per vertex.
Rectangles and lines set locations 2 and 3 to zero.

| Location | Byte offset | Vulkan format | Solid shape | Sprite |
| --- | --- | --- | --- | --- |
| 0 | 0 | `VK_FORMAT_R32G32_SFLOAT` | Clip-space X and Y | Clip-space X and Y |
| 1 | 8 | `VK_FORMAT_R8G8B8A8_UNORM` | Straight RGBA | Straight RGBA tint |
| 2 | 12 | `VK_FORMAT_R32G32_SFLOAT` | Logical width and height for circles | Source edge in texels, X and Y |
| 3 | 20 | `VK_FORMAT_R32G32B32A32_SFLOAT` | Circle center X and Y, outer radius, inner radius | Inclusive first and last texel, X and Y for each |

The renderer supplies clip coordinates. For a positive viewport height,
the top left is `(-1, -1)` and the bottom right is `(1, 1)`. The vertex
shader sets Z to 0 and W to 1. Vulkan clip depth runs from 0 to W.
An axis-aligned quad uses two clockwise triangles in this order.

1. Top left, top right, bottom right.
2. Top left, bottom right, bottom left.

## Circle coverage

The solid vertex shader takes the drawable width and height as unsigned
specialization constants 0 and 1. Vulkan sets them when creating the
pipeline for a swapchain extent. The shader divides each logical dimension
by its drawable dimension. Equal dimensions give exactly 1, so reciprocal
rounding cannot shift a pixel center across a circle edge at that scale.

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

Each vertex carries the same straight RGBA color or sprite tint.
Vertex fetch divides each byte by 255. Both vertex shaders pass that
value to the fragment shader at location 0. Solid shapes write it directly
to color attachment 0 for each covered pixel.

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

Alpha 255 is opaque. For source-over blending, the pipeline uses source
alpha and one minus source alpha for RGB. For alpha it uses one and
one minus source alpha. Both operations add the weighted values.

The solid shaders use no descriptors. The CPU transforms the quad corners.
