# Verify images in memory on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [pixel fixture](../fixtures/pixels.jai) and the
[image fixture](../fixtures/image.jai) from the project root in PowerShell.
They import the raylib 6.2 library bundled with Jacket and need no window.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    foreach ($name in 'pixels', 'image') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & ".\build\$name.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
```

Expect one line per group of checks, then `PASS pixels` and `PASS image`.
Each program exits with code `0` on success. The first mismatch prints `FAIL`
with the values and exits with code `1`.

The [guide](../../modules/mrknlib/pixels.md) defines each call.

## Check the formats

`PixelFormat` must have 24 members with raylib's values, 13 uncompressed and
11 compressed.

The test image is 3 by 2 and has six different pixels, in rows from the top:
(255, 0, 0, 255), (0, 255, 0, 128), (0, 0, 255, 0), (51, 102, 204, 51),
(0, 0, 0, 255) and (255, 255, 255, 50). Hand calculation gives the bytes of
the integer formats. Python's `struct` module packed the float values.

| Format | Bytes written, in hex | Pixel 4 reads as |
| --- | --- | --- |
| `UNCOMPRESSED_GRAYSCALE` | `4c 96 1d 62 00 ff` | (98, 98, 98, 255) |
| `UNCOMPRESSED_GRAY_ALPHA` | `4cff 9680 1d00 6233 00ff ff32` | (98, 98, 98, 51) |
| `UNCOMPRESSED_R5G6B5` | `00f8 e007 1f00 3933 0000 ffff` | (49, 101, 206, 255) |
| `UNCOMPRESSED_R8G8B8` | `ff0000 00ff00 0000ff 3366cc 000000 ffffff` | (51, 102, 204, 255) |
| `UNCOMPRESSED_R5G5B5A1` | `01f8 c107 3e00 3333 0100 feff` | (49, 99, 206, 255) |
| `UNCOMPRESSED_R4G4B4A4` | `0ff0 080f f000 c336 0f00 f3ff` | (51, 102, 204, 51) |
| `UNCOMPRESSED_R8G8B8A8` | The bytes in the list above | (51, 102, 204, 51) |
| `UNCOMPRESSED_R32` | `8716993e a245163f d578e93d 9487c53e 00000000 0000803f` | (98, 98, 98, 255) |
| `UNCOMPRESSED_R32G32B32`, `UNCOMPRESSED_R32G32B32A32` | Each channel divided by 255 | As `UNCOMPRESSED_R8G8B8`, `UNCOMPRESSED_R8G8B8A8` |
| `UNCOMPRESSED_R16` | `c934 b238 4c2f 2c36 0000 003c` | (98, 98, 98, 255) |
| `UNCOMPRESSED_R16G16B16`, `UNCOMPRESSED_R16G16B16A16` | Each channel divided by 255 | As `UNCOMPRESSED_R8G8B8`, `UNCOMPRESSED_R8G8B8A8` |

For example, pixel 4 in `UNCOMPRESSED_R5G6B5` has red 51 × 31 / 255 = 6.2, green
102 × 63 / 255 = 25.2 and blue 204 × 31 / 255 = 24.8. The value
6 × 2048 + 25 × 32 + 25 is `0x3339`. Red reads back as
6 × 255 / 31 = 49.4.

The one-bit alpha separates pixel 4 with alpha 51 from pixel 6 with alpha 50.
The fixture writes and reads six pixels at once and one at a time. Bytes on
both sides of the target must not change.

To repeat the float bytes, run
`struct.pack('<f', 0.299).hex()` and `struct.pack('<e', 0.299).hex()` with
each value.

## Check float values

| Input | Expected |
| --- | --- |
| (1.5, -0.5, NaN, 0.5) read as a `Color` | (255, 0, 0, 128) |
| (∞, -∞, 0, NaN) read as a `Color` | (255, 0, 0, 0) |
| The same two in `UNCOMPRESSED_R4G4B4A4`, `UNCOMPRESSED_R5G5B5A1` and `UNCOMPRESSED_R5G6B5` | `f008 f000`, `f801 f800`, `f800 f800` |
| Half floats `4000`, `bc00`, `0001`, `7bff` | 2, -1, 2 to the power -24, 65504 |
| 65519 and 65520 as half floats | `7bff`, `7c00` |
| 1 + 1/2048 and 1 + 3/2048 as half floats | `3c00`, `3c02` |
| 1e-9 and 1e30 as half floats | `0000`, `7c00` |
| Three equal channels of -7, 3.4e38, ∞ and each thousandth from 0 to 1 written to `UNCOMPRESSED_R32` | The same value |

All 65536 values of each 16-bit packed format, of `UNCOMPRESSED_GRAY_ALPHA` and of
`UNCOMPRESSED_R16` must return unchanged after a read and a write. A half float NaN
only has to stay a NaN.

## Check sizes

| Size | Format | Levels | Bytes |
| --- | --- | ---: | ---: |
| 5 by 3 | The 13 uncompressed formats | 1 | 15 pixels times the bytes of one |
| 5 by 5 | DXT1, ETC1, ETC2 RGB | 1 | 32 |
| 5 by 5 | DXT3, DXT5, ETC2 EAC, ASTC 4x4 | 1 | 64 |
| 5 by 3, 3 by 5 | DXT1 | 1 | 16 |
| 17 by 3 | ETC2 EAC | 1 | 80 |
| 7 by 5, 9 by 3 | ASTC 4x4 | 1 | 64, 48 |
| 9 by 3, 3 by 17, 8 by 8, 1 by 1 | ASTC 8x8 | 1 | 32, 48, 16, 16 |
| 1 by 1, 4 by 4, 12 by 4, 16 by 16 | PVRTC | 1 | 32, 32, 48, 128 |
| 5 by 3 | `UNCOMPRESSED_R8G8B8A8` | 3 | 72 |
| 5 by 5 | DXT1 | 3 | 48 |
| 9 by 3 | ASTC 8x8 | 4 | 80 |
| 2147483647 by 1 | `UNCOMPRESSED_GRAYSCALE` | 1 | 2147483647 |

The PVRTC sizes follow the
[Khronos rule](https://registry.khronos.org/OpenGL/extensions/IMG/IMG_texture_compression_pvrtc.txt)
`(max(width, 8) * max(height, 8) * 4 + 7) / 8`.

Zero and negative sizes, format values 0, 25 and -1, zero, negative and extra
mip levels, 65536 by 65536 and 2147483647 by 2147483647 must give an error
and 0. raylib must agree for sizes made of whole blocks.

## Check ownership and failures

The image fixture counts allocations.

- An image made under one allocator, then converted and unloaded under another,
  must use only the first. The count must return to zero.
- Conversions through all formats must leave one allocation. A channel, a
  color array and a palette add one each. Freeing all of them leaves none.
- Unloading an empty image and one that borrows its pixels must do nothing.
- Changing a copy or its source must leave the other unchanged.
- If the allocator returns null, the calls must return an error. A refused
  conversion must leave the same fields and bytes. For a palette of 300 colors
  the check refuses each allocation in turn. Every one must give an error and
  no colors, and leave no memory behind.
- An empty image, zero and negative edges, a huge size, unknown formats, too
  few pixels, wrong level counts and a null pointer must fail in every call.
  Invalid sizes must not reach the allocator.
- An image with two pictures in its data must be valid. Copies, colors, palettes
  and the first level must use the first picture. A conversion must drop the rest.
- Channels -1 and 4 must give an error.
- A 5 by 3 DXT1 image must copy exactly. Converting, reading and filling it
  must return an error and leave its 16 bytes unchanged.
- Pixels just outside the image must return an error, rows and levels `false`.

## Check levels, shapes and conversions

- A 5 by 3 image with three levels has levels of 5 by 3, 2 by 1 and 1 by 1.
  A write to a borrowed level must reach the image. Converting a borrowed
  level must fail, and unloading it must leave the image intact.
- Converting that image to `UNCOMPRESSED_R8G8B8` must keep the colors stored in each level.
- Images of 1 by 1, 300 by 1, 1 by 300, 257 by 3, 256 by 2 and 3 by 5 must
  keep every pixel through six conversions.
- All 256 grays must survive a trip through each format with 8 or more bits
  per channel.
- Converting to the same format must keep the pointer and every byte,
  including NaN and infinity.
- The four channels of the 3 by 2 image must match its list of pixels. A gray
  image gives its gray value for red, green and blue. With
  `UNCOMPRESSED_GRAY_ALPHA`, channel 0 gives the gray and 1 to 3 give the alpha.
- For clear, blue, red, blue, red with alpha 1 and clear, the palette must be
  blue, red and red with alpha 1. Limits of 3 and 4 report a complete
  palette. Limits of 0 and 2 report a cut one. -1 is an error.

## Compare with raylib

| raylib call | Compared | Allowed difference | Observed |
| --- | --- | --- | --- |
| `GetPixelColor` | 53248 channels | 0 or 1 higher | 6493 higher |
| `SetPixelColor` | 114688 bytes, 7 formats | Gray 0 or 1 higher, others none | 4240 higher |
| `ImageFormat` | 169 pairs of formats, 390949 values | 8-bit 0 or 1 higher, packed none, `float32` 4 steps, half float 1 step | 31514 higher, 9135 floats at most 2 steps apart |
| `LoadImageColors`, `GetImageColor` | 53924 channels | 0 or 1 higher. 0 to 7 higher for `UNCOMPRESSED_R5G6B5` and `UNCOMPRESSED_R5G5B5A1`. | 12506 higher |
| `ImageFromChannel` | 40443 pixels | 0 or 1 higher | 7597 higher |
| `LoadImagePalette` | Limits 1, 5, 40, 255, 256 and 300 | None | 188 colors when complete |
| `GenImageColor`, `ImageCopy` | 24 and 72 bytes | None | None |

A step is the gap between neighboring float values. raylib calculates in
`float32` and multiplies by `1.0f/31`, so its rounding errors add up.
The [guide](../../modules/mrknlib/pixels.md#differences-from-raylib)
explains every other difference.

raylib reads the one-channel float formats as red only in `ImageFormat`,
`LoadImageColors` and `GetImageColor`. For `ImageFormat` the fixture gives
raylib the same gray in three channels. For the other two it compares red and
checks that raylib's green and blue are 0. Values outside 0 to 1 are left out
because raylib does not define their bytes.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the programs exit,
remove only the files this run created in `build/`.
