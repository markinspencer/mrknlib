# Images in memory

An `Image` holds pixels that your program can read and change. It needs no
window. A [`Texture2D`](textures.md) lives on the graphics card and is drawn
into the window. `load_texture_from_image(image)` makes a texture from an image.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := gen_image_color(3, 2, SKYBLUE);
    if error { print("%\n", error); return; }
    defer unload_image(image);

    image_draw_pixel(*image, 0, 1, RED);
    print("% %\n", get_image_color(image, 0, 1), image.data.count);

    image_format(*image, .UNCOMPRESSED_R8G8B8);
    print("% %\n", image.format, image.data.count);
}
```

This prints `{230, 41, 55, 255} 24` and `UNCOMPRESSED_R8G8B8 18`.

| raylib | Jai |
| --- | --- |
| `GenImageColor` | `image, error := gen_image_color(width, height, color);` |
| `ImageCopy` | `copy, error := image_copy(image);` |
| `UnloadImage` | `unload_image(image);` |
| `IsImageValid` | `ok, error := is_image_valid(image);` |
| `ImageFormat` | `ok, error := image_format(*image, new_format);` |
| `ImageFromChannel` | `gray, error := image_from_channel(image, 1);` |
| `LoadImageColors` | `colors, error := load_image_colors(image);` |
| `LoadImagePalette` | `palette, error, complete := load_image_palette(image, max_palette_size);` |
| `UnloadImageColors`, `UnloadImagePalette` | `array_free(colors);` |
| `GetImageColor` | `color, error := get_image_color(image, x, y);` |
| `GetPixelColor` | `color, error := get_pixel_color(bytes, format);` |
| `SetPixelColor` | `ok, error := set_pixel_color(bytes, color, format);` |
| `GetPixelDataSize` | `size, error := get_pixel_data_size(width, height, format);` |

[Loading and saving](image-files.md), [editing](image-editing.md) and
[drawing into an image](image-painting.md) have their own guides.

## The image

| Field | Meaning |
| --- | --- |
| `data` | The bytes of the pixels, row by row from the top, without gaps |
| `width`, `height` | Size in pixels |
| `mipmaps` | Number of stored sizes, 1 by default |
| `format` | [`PixelFormat`](#formats), `.UNCOMPRESSED_R8G8B8A8` by default |
| `allocator` | Where `data` came from. Empty if the image only borrows its pixels. |

With `mipmaps` above 1, the smaller copies of the picture follow the large one.
Each has half the width and height, rounded down and at least 1.

`data` may hold more than one picture. Every call uses the first one. That is
how the frames of an [animation](image-files.md#animations) are stored.

To use pixels that you already have, write the image yourself:

```jai
colors := Color.[RED, GREEN, BLUE, WHITE];
image := Image.{data = .{size_of(type_of(colors)), xx colors.data}, width = 2, height = 2};
texture := load_texture_from_image(image);
```

Such an image borrows the pixels, and changes reach them. `unload_image` does
nothing to it. For pixels of its own, call `image_copy(image)`.

## Who frees what

Every call that makes an image takes memory from `context.allocator`. Free the
image with `unload_image(image)`, once. After `other := image` both names mean
the same pixels, so unload only one of them. `image_copy` makes a second image.

Calls that change an image take its address, such as `image_format(*image, ...)`.
They keep using the memory of that image. If one fails, it returns `false` and
a reason, and the image stays as it was. An image that borrows its pixels cannot
change its size or format.

Free the arrays of `load_image_colors` and `load_image_palette` with
`array_free`.

## Single pixels and rows

- `get_image_color(image, x, y)` returns a color. Outside the image it returns
  `BLANK` and an error. To write one pixel, use `image_draw_pixel`.
- `image_row(image, y)` returns the bytes of one row. Writing to them changes
  the image.
- `image_level(image, level)` returns one of the stored sizes as an image that
  borrows its pixels. Level 0 is the largest.
- `read_pixels(bytes, format, colors)` and `write_pixels(bytes, format, colors)`
  convert many pixels at once. They take `[] Color`, or `[] Vector4` for values
  without rounding.
- `bytes_per_pixel(format)` is 0 for a compressed format.
- `full_mip_levels(width, height)` counts the sizes down to 1 by 1, and
  `next_mip_size(width, height)` returns the next smaller one.

This makes a gradient by hand:

```jai
image := gen_image_color(256, 64, BLACK);
for y: 0..image.height - 1 {
    row := image_row(image, y);
    for x: 0..image.width - 1 {
        set_pixel_color(array_view(row, x * 4, 4), .{xx x, 0, 128, 255}, image.format);
    }
}
```

`image_from_channel(image, selected_channel)` returns one channel as a gray
image: 0 is red, 1 green, 2 blue and 3 alpha. With `.UNCOMPRESSED_GRAY_ALPHA`, 0
is gray and every other number is alpha.

`load_image_palette(image, max_palette_size)` lists the different colors in the
order they first appear and leaves out pixels with an alpha of 0. `complete` is
`false` if the image has more colors than you asked for.

## Formats

The names and values are raylib's, without `PIXELFORMAT_`. The channels lie in
memory in the order of the name.

| `PixelFormat` | Value | Bytes per pixel |
| --- | ---: | --- |
| `UNCOMPRESSED_GRAYSCALE` | 1 | 1 |
| `UNCOMPRESSED_GRAY_ALPHA` | 2 | 2 |
| `UNCOMPRESSED_R5G6B5` | 3 | 2 |
| `UNCOMPRESSED_R8G8B8` | 4 | 3 |
| `UNCOMPRESSED_R5G5B5A1` | 5 | 2 |
| `UNCOMPRESSED_R4G4B4A4` | 6 | 2 |
| `UNCOMPRESSED_R8G8B8A8` | 7 | 4 |
| `UNCOMPRESSED_R32` | 8 | 4, one `float32` of gray |
| `UNCOMPRESSED_R32G32B32` | 9 | 12 |
| `UNCOMPRESSED_R32G32B32A32` | 10 | 16 |
| `UNCOMPRESSED_R16` | 11 | 2, one half float of gray |
| `UNCOMPRESSED_R16G16B16` | 12 | 6 |
| `UNCOMPRESSED_R16G16B16A16` | 13 | 8 |

| Compressed | Value | Bytes per block |
| --- | ---: | --- |
| `COMPRESSED_DXT1_RGB`, `COMPRESSED_DXT1_RGBA` | 14, 15 | 8 for 4 by 4 pixels |
| `COMPRESSED_DXT3_RGBA`, `COMPRESSED_DXT5_RGBA` | 16, 17 | 16 for 4 by 4 pixels |
| `COMPRESSED_ETC1_RGB`, `COMPRESSED_ETC2_RGB` | 18, 19 | 8 for 4 by 4 pixels |
| `COMPRESSED_ETC2_EAC_RGBA` | 20 | 16 for 4 by 4 pixels |
| `COMPRESSED_PVRT_RGB`, `COMPRESSED_PVRT_RGBA` | 21, 22 | 8 for 4 by 4 pixels, at least 2 by 2 blocks |
| `COMPRESSED_ASTC_4x4_RGBA` | 23 | 16 for 4 by 4 pixels |
| `COMPRESSED_ASTC_8x8_RGBA` | 24 | 16 for 8 by 8 pixels |

You can store, copy and measure compressed images and make textures from them. Calls
that read or change their pixels return an error.
[`image_decompress`](image-files.md#compressed-pictures) turns DXT and ETC blocks into
normal pixels.

`image_format` rounds to the nearest value.

- Gray is 0.299 red + 0.587 green + 0.114 blue.
- A format without alpha counts as opaque.
- The one bit of alpha in `UNCOMPRESSED_R5G5B5A1` is set above 50 of 255.
- The float formats keep values below 0 and above 1. The others clamp them.
- All stored sizes are converted.

## Errors and limits

A width or height below 1, a format that does not exist, too many `mipmaps` or
`data` that is too short give an error. All sizes of an image together can hold
`MAX_IMAGE_BYTES`, which is 2147483647 bytes.

## Differences from raylib

- `image_format` keeps stored smaller sizes and converts them. raylib makes new
  ones from the first.
- raylib drops the fraction when it writes a channel, so its values are the same
  or one lower.
- raylib reads white in `UNCOMPRESSED_R5G6B5` as 248, 252, 248. Here it is 255.
- `GetImageColor`, `LoadImageColors` and `ImageFormat` read a gray float image as
  red. Here it is always gray.
- raylib turns half floats above 65504 into a NaN. Here they become infinity from
  65520 up.
- `SetPixelColor` ignores the float formats. `set_pixel_color` writes them.
- `GetPixelDataSize` is too small for compressed sizes that do not fill whole
  blocks.
- `ImageFromChannel` takes another channel if the one you ask for is missing.
  Here a missing alpha is 255, as everywhere else, and a number outside 0 to 3 is
  an error.
- `LoadImagePalette` fills the rest of its array with transparent black. Here the
  array ends after the last color.

The [image scenario](../../verification/scenarios/pixels.md) checks these calls.
