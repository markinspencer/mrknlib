# Images in memory

An `Image` owns pixels that a program can read and change. It needs no
window. A `Texture` lives on the graphics card and is separate. To draw an
`.RGBA8` image, pass its size and pixels to `create_texture`.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := create_image(3, 2, SKYBLUE);
    if error { print("%\n", error); return; }
    defer release_image(*image);

    row := image_row(image, 1);
    write_pixel(row, image.format, RED);
    print("% %\n", read_pixel(image, 0, 1), image.pixels.count);

    converted, convert_error := convert_image(*image, .RGB8);
    if !converted { print("%\n", convert_error); return; }
    print("% %\n", image.format, image.pixels.count);
}
```

This prints `{230, 41, 55, 255} 24` and `RGB8 18`.

| raylib | Jai |
| --- | --- |
| `GenImageColor` | `image, error := create_image(width, height, color);` |
| `ImageCopy` | `copy, error := copy_image(image);` |
| `UnloadImage` | `release_image(*image);` |
| `IsImageValid` | `image_is_valid(image)` |
| `ImageFormat` | `ok, error := convert_image(*image, format);` |
| `ImageFromChannel` | `gray, error := image_from_channel(image, .GREEN);` |
| `LoadImageColors` | `colors, error := image_colors(image);` |
| `LoadImagePalette` | `palette, complete, error := image_palette(image, limit);` |
| `UnloadImageColors`, `UnloadImagePalette` | `array_free(colors);` |
| `GetImageColor` | `color, ok := read_pixel(image, x, y);` |
| `GetPixelColor` | `color, ok := read_pixel(bytes, format);` |
| `SetPixelColor` | `ok, error := write_pixel(bytes, format, color);` |
| `GetPixelDataSize` | `bytes, error := pixel_data_size(width, height, format);` |

## The image

| Field | Meaning |
| --- | --- |
| `width`, `height` | Size of the first mip level in pixels |
| `format` | `Pixel_Format`, `.RGBA8` by default |
| `mip_levels` | Number of stored levels, 1 by default |
| `pixels` | Bytes of every level, largest first, with no padding |
| `allocator` | The allocator that owns `pixels` |

Rows run from the top. Each smaller level has half the width and height,
rounded down and at least 1.

`create_image` fills every level with one color, transparent black by
default. `image_from_pixels(width, height, pixels, format, mip_levels)`
copies bytes that are already in the right order. It returns an error unless
the count matches exactly.

## Ownership

`create_image`, `image_from_pixels`, `copy_image` and `image_from_channel`
allocate with `context.allocator` and store it in the image.
`release_image` frees the pixels with the stored allocator and resets the
image. Releasing an empty image does nothing. Copying the struct with `=`
shares the pixels, so release only one of the two. Use `copy_image` for
independent pixels.

Calls that edit an image take its address. They keep using the stored
allocator, even when `context.allocator` has changed. On failure they return
`false` and an error, and leave the image as it was.

An image without an allocator borrows its pixels. `image_level` returns one,
and a literal such as `Image.{width = 4, height = 4, pixels = bytes}` makes
one. Reading and copying work. Writing changes the original pixels.
Converting it to another format returns an error. Releasing it frees nothing.

`image_colors` and `image_palette` return an array from `context.allocator`.
Free it with `array_free` and the same allocator.

To write an edit that changes the size or format, make the result with
`create_replacement`. It uses the allocator stored in the image and rejects
invalid and borrowed images.

```jai
halve_width :: (image: *Image) -> bool, error: string {
    smaller, error := create_replacement(image.*, max(image.width / 2, 1), image.height, image.format);
    if error return false, error;
    pixel_size := bytes_per_pixel(image.format);
    for y: 0..smaller.height-1 {
        from, to := image_row(image.*, y), image_row(smaller, y);
        for x: 0..smaller.width-1 memcpy(*to[x * pixel_size], *from[x * 2 * pixel_size], pixel_size);
    }
    release_image(image);
    image.* = smaller;
    return true, "";
}
```

## Pixels, rows and levels

- `image_row(image, y)` returns the bytes of one row and `ok`. Writes to it
  change the image. Compressed images have levels but no rows.
- `image_level(image, level)` returns one mip level as a borrowed image and
  `ok`. Level 0 is the largest. The row, pixel and color calls read level 0,
  so pass them a level to read another.
- `read_pixels(bytes, format, colors)` and `write_pixels(bytes, format,
  colors)` handle many pixels in one call, such as a row. They take
  `[] Color` or `[] Vec4`. Use `Vec4` to keep float values and to calculate
  without rounding between steps. Both return `ok` and an error.
- `bytes_per_pixel(format)` is 0 for a compressed format.
- `full_mip_levels(width, height)` counts the levels down to 1 by 1.
  `next_mip_size(width, height)` gives the next smaller size.

Nothing reads or writes outside the given bytes. A position outside the image
returns `BLANK` and `false`. So does a pixel in an invalid image.

## Formats

The values match raylib's. Names in the raylib column omit `PIXELFORMAT_`.
Channels appear in memory in the order of the name. The 16-bit packed formats
put the first channel in the highest bits of a little-endian `u16`.

| `Pixel_Format` | raylib | Value | Bytes |
| --- | --- | ---: | --- |
| `GRAY8` | `UNCOMPRESSED_GRAYSCALE` | 1 | 1 |
| `GRAY_ALPHA8` | `UNCOMPRESSED_GRAY_ALPHA` | 2 | 2 |
| `R5G6B5` | `UNCOMPRESSED_R5G6B5` | 3 | 2 |
| `RGB8` | `UNCOMPRESSED_R8G8B8` | 4 | 3 |
| `R5G5B5A1` | `UNCOMPRESSED_R5G5B5A1` | 5 | 2 |
| `R4G4B4A4` | `UNCOMPRESSED_R4G4B4A4` | 6 | 2 |
| `RGBA8` | `UNCOMPRESSED_R8G8B8A8` | 7 | 4 |
| `GRAY32F` | `UNCOMPRESSED_R32` | 8 | 4 |
| `RGB32F` | `UNCOMPRESSED_R32G32B32` | 9 | 12 |
| `RGBA32F` | `UNCOMPRESSED_R32G32B32A32` | 10 | 16 |
| `GRAY16F` | `UNCOMPRESSED_R16` | 11 | 2 |
| `RGB16F` | `UNCOMPRESSED_R16G16B16` | 12 | 6 |
| `RGBA16F` | `UNCOMPRESSED_R16G16B16A16` | 13 | 8 |
| `DXT1_RGB` | `COMPRESSED_DXT1_RGB` | 14 | 8 per 4 by 4 block |
| `DXT1_RGBA` | `COMPRESSED_DXT1_RGBA` | 15 | 8 per 4 by 4 block |
| `DXT3_RGBA` | `COMPRESSED_DXT3_RGBA` | 16 | 16 per 4 by 4 block |
| `DXT5_RGBA` | `COMPRESSED_DXT5_RGBA` | 17 | 16 per 4 by 4 block |
| `ETC1_RGB` | `COMPRESSED_ETC1_RGB` | 18 | 8 per 4 by 4 block |
| `ETC2_RGB` | `COMPRESSED_ETC2_RGB` | 19 | 8 per 4 by 4 block |
| `ETC2_EAC_RGBA` | `COMPRESSED_ETC2_EAC_RGBA` | 20 | 16 per 4 by 4 block |
| `PVRTC_RGB` | `COMPRESSED_PVRT_RGB` | 21 | 8 per 4 by 4 block, at least 2 by 2 blocks |
| `PVRTC_RGBA` | `COMPRESSED_PVRT_RGBA` | 22 | 8 per 4 by 4 block, at least 2 by 2 blocks |
| `ASTC_4X4_RGBA` | `COMPRESSED_ASTC_4x4_RGBA` | 23 | 16 per 4 by 4 block |
| `ASTC_8X8_RGBA` | `COMPRESSED_ASTC_8x8_RGBA` | 24 | 16 per 8 by 8 block |

Compressed images can be stored, copied, measured and split into levels.
Filling, reading and converting them returns an error, as raylib refuses it
with a warning.

## Sizes

`pixel_data_size(width, height, format, mip_levels)` adds up whole blocks for
every level. A 5 by 5 `DXT1_RGB` level needs 4 blocks, or 32 bytes.

All levels of an image together must fit in `MAX_IMAGE_BYTES`, which is
2147483647 bytes. raylib has nearly the same limit for one level. A width or
height below 1, an unknown format, too many mip levels and a size above the
limit return an error before anything is allocated. `image_colors`,
`image_palette` and `image_from_channel` also need the image to fit the limit
as `RGBA8`.

## Conversion

- A value between two steps rounds to the nearest one.
- Gray is 0.299 red + 0.587 green + 0.114 blue.
- A format without alpha reads as opaque.
- The one-bit alpha of `R5G5B5A1` is set for an alpha above 50 of 255.
- Float formats keep values outside 0 to 1. Integer formats clamp them. A NaN
  becomes 0 in an integer format and stays a NaN in a float format.
- Every stored mip level is converted.
- Converting to the same format changes nothing.
- A conversion to a format with at least the same channels and precision and
  back restores the original values.

`image_from_channel` returns a `GRAY8` image with one level. Red, green and
blue of a gray image are the gray value. Alpha of a format without alpha
is 255.

`image_palette` lists the distinct colors in the order they first appear and
skips pixels with zero alpha, as raylib does. `complete` is `false` if the
image has more colors than `limit`.

## Differences from raylib

- raylib drops the fraction when it writes 8-bit channels, so its values are
  the same or one lower.
- `GetImageColor` and `LoadImageColors` scale 5 and 6-bit channels by 8 and 4.
  White in `R5G6B5` reads as 248, 252, 248. Here it reads as 255, 255, 255.
- raylib writes gray to the one-channel float formats. `GetPixelColor` reads
  it back as gray, but `GetImageColor`, `LoadImageColors` and `ImageFormat`
  read it as red with no green or blue. Converting to gray and back darkens
  the image to 0.299. Here these formats always read as gray.
- `ImageFormat` replaces custom mip levels with new ones built from the first.
- raylib turns infinity and large values such as 70000 into a NaN half float.
  Here every value from 65520 up becomes infinity. A value halfway between two half floats goes to the
  even one. raylib rounds it away from zero.
- Float values outside 0 to 1 and NaN have no defined byte value in raylib.
- `SetPixelColor` ignores the float formats. `write_pixel` writes them.
- `GetPixelDataSize` multiplies bits by pixels and is too small for
  compressed sizes that are not whole blocks. It gives 12 bytes for a 5 by 5
  DXT1 level, and 0 for a 1 by 1 ASTC 8x8 level. It also returns 16 instead
  of 8 for ETC1 and ETC2 RGB levels below 4 by 4, and ignores the PVRTC
  minimum of 2 by 2 blocks.
- `ImageFromChannel` replaces a missing channel with another one. Here a
  missing alpha is opaque.
- `LoadImagePalette` fills its unused entries with transparent black and
  gives no result to tell a full palette from a cut one. A limit of 0 writes
  outside its array. Here it returns an empty palette.

[Image files](image-files.md) · [Generating and editing](image-editing.md) · [Painting](image-painting.md) ·
[Color guide](colors.md) · [Image scenario](../../verification/scenarios/pixels.md)
