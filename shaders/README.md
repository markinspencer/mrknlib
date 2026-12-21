# Vulkan rectangle shaders

The [shader build](../tools/build-shaders.ps1) tests DXC by compiling a small
HLSL shader to SPIR-V. It checks the Vulkan SDK `Bin` folder first, then
`PATH`. The build reports the selected compiler and version. The tested
Windows x64 setup uses DXC 1.10.0.5607 from Vulkan SDK 1.4.370.0.

Each stage depends only on its HLSL file. Both use
`-spirv -fspv-target-env=vulkan1.0 -E main`. The build runs
`spirv-val --target-env vulkan1.0` on each module before publishing either
file in `build\shaders`.

| Stage | Source | Profile | Module |
| --- | --- | --- | --- |
| Vertex | [rectangle.vert.hlsl](rectangle.vert.hlsl) | `-T vs_6_0` | `rectangle.vert.spv` |
| Fragment | [rectangle.frag.hlsl](rectangle.frag.hlsl) | `-T ps_6_0` | `rectangle.frag.spv` |

## Vertex input

Binding 0 advances once per vertex with a 12-byte stride.

| Location | Byte offset | Vulkan format | Input |
| --- | --- | --- | --- |
| 0 | 0 | `VK_FORMAT_R32G32_SFLOAT` | Clip-space X and Y |
| 1 | 8 | `VK_FORMAT_R8G8B8A8_UNORM` | Red, green, blue, alpha |

The renderer supplies clip coordinates. For a positive viewport height,
the top left is `(-1, -1)` and the bottom right is `(1, 1)`. The vertex
shader sets Z to 0 and W to 1. Vulkan clip depth runs from 0 to W.
The two clockwise triangles use the corners in this order.

1. Top left, top right, bottom right.
2. Top left, bottom right, bottom left.

## Color and bindings

Each vertex of a solid rectangle has the same straight RGBA color.
Vertex fetch divides each byte by 255. The vertex shader sends the
result to the fragment shader at location 0. The fragment shader writes it
unchanged to color attachment 0. The shaders do no color space conversion.
Use a UNORM attachment to preserve the channel values for opaque draws.

Alpha 255 is opaque. For source-over blending, the pipeline uses source
alpha and one minus source alpha for RGB. For alpha it uses one and
one minus source alpha. Both operations add the weighted values.

Neither stage uses descriptor sets, push constants, matrices, UVs, or textures.
