# Verify compressed textures on Windows

The [fixture](../fixtures/block_textures.jai) draws compressed textures beside the
same pictures unpacked by `image_decompress`, once per renderer. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. The second fixture compares with raylib 6.2 from
Jacket's `Extensions/Raylib`.

```powershell
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($name in 'block_textures', 'block_textures_raylib') {
        powershell.exe -NoProfile -File tools/build-project.ps1 -Source "verification/fixtures/$name.jai" -Backend $backend -OutputDirectory "build/$name-$backend"
        if ($LASTEXITCODE) { throw "The build of $name failed for $backend" }
        & "build/$name-$backend/$name.exe"
        if ($LASTEXITCODE) { throw "$name failed on $backend" }
    }
}
```

Expect `PASS block textures`, `PASS block textures like raylib` and exit code 0.
The only allowed Direct3D 12 message is warning 820 about a clear value. Expect no
Vulkan validation errors or warnings.

## What the first fixture checks

- DXT1 with and without alpha, DXT3, DXT5, ETC1, ETC2 RGB and ETC2 RGBA in 64 by
  64 pixels with one and seven levels, 20 by 12, 13 by 7 and 1 by 1. It draws each
  level as a sprite, through a shader that swaps red and blue, and on a mesh, over
  black and over white.
- `Texture2D.format` names the blocks if they stay on the graphics card and
  `UNCOMPRESSED_R8G8B8A8` if they were unpacked.
- `load_image_from_texture` returns the same blocks. `update_texture` and
  `gen_texture_mipmaps` give a reason and change nothing. Every filter and wrap
  mode works.
- ASTC and PVRT give a reason if the graphics card does not read them. If it reads
  ASTC, four blocks must show their four colors.
- A cubemap, a model and an FNT font take pictures with blocks.
- 32 textures of 2048 by 2048 pixels must take the memory of their blocks within
  5%, as DXGI counts it for the process.

## Results of 2026-12-29

| Format | GeForce RTX 2060, Vulkan | GeForce RTX 2060, Direct3D 12 | SwiftShader, Vulkan |
| --- | --- | --- | --- |
| DXT1, DXT3 | Blocks, off by at most 5 | Blocks, off by at most 5 | Blocks, off by at most 1 |
| DXT5 | Blocks, off by at most 7 | Blocks, off by at most 7 | Blocks, off by at most 2 |
| ETC1, ETC2 | Unpacked, equal | Unpacked, equal | Blocks, equal |
| ASTC | An error | An error | Blocks, equal |
| PVRT | An error | An error | An error |

The numbers are the largest difference of a channel, out of 255. Graphics cards may
round the two middle colors of a DXT block in their own way. The fixture allows 8.
A DXT1 texture of 2048 by 2048 pixels took 2097152 bytes on both renderers and
16777216 bytes unpacked.

SwiftShader is a Vulkan driver without a graphics card. Chrome brings one along. Set
`VK_DRIVER_FILES` to its `vk_swiftshader_icd.json` to use it.

The second fixture draws the same blocks with raylib. All pixels of DXT1, DXT3, DXT5
and ETC2 in 64 by 64 and 13 by 7 pixels were equal on both renderers. raylib gave no
texture for ETC1, PVRT and ASTC on this computer.

Files of two encoders were checked by eye beside their source picture, compressed
and unpacked, at full size and with smaller levels. The DDS encoder of Windows gave
DXT1, DXT3 and DXT5. The NVIDIA driver for OpenGL gave these and both forms of ETC2.
Windows writes DDS files with a `DX10` header, which neither raylib nor mrknlib reads,
so its blocks got the older header for this check. No encoder for ASTC and PVRT was at
hand.

To check the way for graphics cards that cannot take DXT textures of any size, let
`can_show_blocks` in [textures.jai](../../modules/mrknlib/d3d12/textures.jai) return
`false` after its first check. The fixture must still pass on Direct3D 12.
