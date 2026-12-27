# Generate and edit images

These calls make and change an `Image` in memory. They need no window. The
[image guide](pixels.md) explains the type, its formats and who owns the
pixels.

```jai
#import "Basic";
#import "Math";
#import "mrknlib";

main :: () {
    image, error := gradient_image(6, 4, PI / 2, RED, BLUE);
    if error { print("%\n", error); return; }
    defer release_image(*image);

    done, edit_error := crop_image(*image, .{1, 0, 4, 3});
    if !done { print("%\n", edit_error); return; }
    turn_image(*image);
    adjust_image_brightness(*image, 0.5);
    print("% by %, first pixel %\n", image.width, image.height, read_pixel(image, 0, 0));
}
```

This prints `3 by 4, first pixel {220, 156, 174, 255}`.

## Rules for every edit

- An edit takes the address of an image and returns `bool` and an error. A
  call that makes an image returns it with an error. Release a new image with
  `release_image(*image)`.
- A failed call leaves the image exactly as it was and frees its own memory.
  Bad arguments give an error. raylib often ignores them.
- All 13 uncompressed formats work and an edit keeps the format. Only
  `mask_alpha` and `dither_image` can change it. Compressed images give an
  error.
- Edits calculate with floats and round once at the end, to the nearest value.
  Float formats keep results outside 0 to 1. Integer formats clamp them.
- An edit works on the largest mip level and drops the others. The memory of
  dropped levels can stay reserved until you release the image. Call
  `build_mip_levels` last.
- New pixels and working memory come from the allocator stored in the image.
- `flip_image`, half turns and the calls that [change the
  pixels](#change-the-pixels) also work on an image that borrows its pixels,
  such as an `image_level`. Their working memory then comes from
  `context.allocator`. `dither_image`, `mask_alpha` with a change of format
  and the other edits need new pixels and return an error. A crop, a trim, a
  turn, a rotation or a resize that changes nothing succeeds and only drops
  the smaller levels from your `Image`.
- Angles are radians.

## Generate

Every call returns an `.RGBA8` image from `context.allocator`.

| raylib | Jai |
| --- | --- |
| `GenImageGradientLinear` | `image, error := gradient_image(width, height, angle, start, end);` |
| `GenImageGradientRadial` | `image, error := radial_gradient_image(width, height, solid_share, inner, outer);` |
| `GenImageGradientSquare` | `image, error := square_gradient_image(width, height, solid_share, inner, outer);` |
| `GenImageChecked` | `image, error := checked_image(width, height, cell_width, cell_height, first, second);` |
| `GenImageWhiteNoise` | `image, error := white_noise_image(width, height, white_share);` |
| `GenImagePerlinNoise` | `image, error := perlin_noise_image(width, height, scale, offset_x, offset_y);` |
| `GenImageCellular` | `image, error := cellular_image(width, height, cell_size);` |

- `gradient_image` runs from top to bottom at angle 0 and from left to right
  at `PI / 2`. The two outermost pixels along the angle get exactly `start`
  and `end`. An image that is one pixel long in that direction gets the middle
  color.
- `solid_share` is raylib's density, from 0 to 1. The inner color fills that
  share of the way to the edge before it fades. At 1 the edge is hard. The
  center is at `width / 2`, `height / 2`, measured from the corner of each
  pixel as raylib does, so the right and bottom sides end a little earlier.
- `white_share` is the chance of a white pixel, from 0 to 1. raylib uses only
  whole percents of it.
- `perlin_noise_image` always gives the same pixels for the same arguments.
  `scale` is the number of noise cells along the shorter side. The offsets
  move the view in pixels. The pattern uses the tables of `stb_perlin`, which
  is in the public domain.
- `cellular_image` puts one point in each whole cell and makes a pixel
  brighter with its distance to the nearest point. Partial cells on the right
  and bottom have no point. An image smaller than one cell is white.

White noise and cells draw from `random_value`. Call `set_random_seed` first
to get the same image again. The pixels differ from raylib's for the same
seed. To use another generator, pass a procedure that takes the lowest and
highest value and returns one between them:
`white_noise_image(64, 64, 0.5, my_random_value)`.

## Change the shape

| raylib | Jai |
| --- | --- |
| `ImageFromImage` | `region, error := image_region(image, rectangle);` |
| `ImageCrop` | `done, error := crop_image(*image, rectangle);` |
| `ImageResizeCanvas` | `done, error := resize_canvas(*image, width, height, x, y, fill);` |
| `ImageToPOT` | `done, error := pad_to_power_of_two(*image, fill);` |
| `GetImageAlphaBorder` | `border, error := image_alpha_border(image, threshold);` |
| `ImageAlphaCrop` | `done, error := trim_transparent(*image, threshold);` |
| `ImageFlipHorizontal` | `done, error := flip_image(*image, .LEFT_RIGHT);` |
| `ImageFlipVertical` | `done, error := flip_image(*image, .TOP_BOTTOM);` |
| `ImageRotateCW` | `done, error := turn_image(*image);` |
| `ImageRotateCCW` | `done, error := turn_image(*image, -1);` |
| `ImageRotate` | `done, error := rotate_image(*image, clockwise_angle);` |
| `ImageResize` | `done, error := resize_image(*image, width, height);` |
| `ImageResizeNN` | `done, error := resize_image(*image, width, height, .NEAREST);` |
| `ImageMipmaps` | `done, error := build_mip_levels(*image);` |

- Position, width and height of a rectangle each drop their fraction, as in
  raylib. `crop_image` first clips the rectangle to the image. `image_region`
  returns an error if the rectangle reaches outside. Both return an error if
  less than one whole pixel is left. The region is a copy from
  `context.allocator`.
- `resize_canvas` puts the image at `x`, `y` on a new canvas. Negative values
  cut off the left and top. The defaults are 0, 0 and transparent black.
- A pixel is visible if its alpha is above the threshold, which is 0 by
  default. Formats without alpha are fully visible. If nothing is visible,
  both calls return an error.
- `turn_image` takes any number of clockwise quarter turns. It moves pixels
  without changing them.
- `rotate_image` grows the image to hold the result and leaves the corners
  transparent black, or black without alpha. It blends the four nearest
  pixels. Quarter turns give the same pixels as `turn_image`.
- `.BICUBIC` uses the filters that raylib uses, chosen for each axis.
  Catmull-Rom grows and Mitchell shrinks. Edge pixels repeat. A growing edge
  can overshoot slightly.
- `.NEAREST` copies whole pixels, so it never makes a new color.
- `build_mip_levels` replaces all smaller levels down to 1 by 1. Each is a
  Mitchell reduction of the one before.

## Change the pixels

| raylib | Jai |
| --- | --- |
| `ImageColorTint` | `done, error := tint_image(*image, tint);` |
| `ImageColorInvert` | `done, error := invert_image(*image);` |
| `ImageColorGrayscale` | `done, error := convert_image(*image, .GRAY8);` |
| `ImageColorContrast` | `done, error := adjust_image_contrast(*image, contrast / 100.0);` |
| `ImageColorBrightness` | The loop below. `adjust_image_brightness` works differently. |
| `ImageColorReplace` | `done, error := replace_image_color(*image, color, replacement);` |
| `ImageAlphaClear` | `done, error := clear_transparent(*image, color, threshold);` |
| `ImageAlphaMask` | `done, error := mask_alpha(*image, mask);` |
| `ImageAlphaPremultiply` | `done, error := premultiply_alpha(*image);` |
| `ImageBlurGaussian` | `done, error := blur_image(*image, radius);` |
| `ImageKernelConvolution` | `done, error := convolve_image(*image, kernel);` |
| `ImageDither` | `done, error := dither_image(*image, .R5G6B5);` |

- `adjust_image_contrast` and `adjust_image_brightness` take the amounts of
  the [color functions](colors.md), from -1 to 1. In the formats with 8 bits
  per channel each pixel becomes exactly what `color_contrast` or
  `color_brightness` returns. raylib's contrast from -100 to 100 is the same
  formula with 100 times the amount.
- raylib brightens a color and an image in different ways. `ColorBrightness`
  moves it toward white or black. `ImageColorBrightness` adds a number from
  -255 to 255. A gray of 100 becomes 131 at an amount of 0.2 and 151 with 51
  added. The example below adds steps to a valid uncompressed image.
  It returns `false` for an invalid or compressed image without changing it.

```jai
add_brightness :: (image: *Image, steps: s32) -> bool {
    base, valid := image_level(image.*, 0);
    size := bytes_per_pixel(image.format);
    if !valid || !size return false;

    change := Vector4.{steps / 255.0, steps / 255.0, steps / 255.0, 0};
    pixel: [1] Vector4;
    rest := base.pixels;
    while rest {
        read_pixels(rest, image.format, pixel);
        pixel[0] += change;
        write_pixels(rest, image.format, pixel);
        rest = array_view(rest, size);
    }
    image.pixels = base.pixels;
    image.mip_levels = 1;
    return true;
}
```

Call `add_brightness(*image, 51)` on the owning image. It keeps the original
allocation and drops the smaller levels. To use them again, call
`done, error := build_mip_levels(*image);` after the last edit. A borrowed
view cannot update its owner's level count.

- `replace_image_color` compares 8-bit colors, including alpha. Pixels that do
  not match keep their exact bytes.
- `clear_transparent` overwrites pixels whose alpha is at or below the
  threshold. The defaults are transparent black and 0.
- `mask_alpha` uses the brightness of `mask` as the new alpha. The mask must
  have the size of the image. Its own alpha is ignored. Formats that cannot
  hold the mask change to one that can. If the mask shares pixels with the
  image, the edit uses the mask values from before the first write.

| Format | After `mask_alpha` |
| --- | --- |
| `GRAY8`, `GRAY_ALPHA8` | `GRAY_ALPHA8` |
| `RGB8`, `RGBA8`, `R5G6B5`, `R5G5B5A1`, `R4G4B4A4` | `RGBA8` |
| `GRAY32F`, `RGB32F`, `RGBA32F` | `RGBA32F` |
| `GRAY16F`, `RGB16F`, `RGBA16F` | `RGBA16F` |

- `blur_image` averages each pixel with its neighbors up to `radius` away, four
  times in each direction. At the borders it averages the pixels that exist.
- `convolve_image` takes a square kernel, row by row from the top left. The
  middle value weighs the pixel itself. With an even width the middle is the
  first pixel right of and below the center. Edge pixels repeat.
- `dither_image` spreads rounding errors to nearby pixels with the
  Floyd-Steinberg weights. It converts to `R5G6B5`, `R5G5B5A1` or `R4G4B4A4`.
  Alpha is not dithered and rounds as in `convert_image`.

## Alpha and hidden colors

Resizing with `.BICUBIC`, mip levels, rotation and blur weigh each color by its
alpha. The color of a clear pixel never shows in the result. A result with no
alpha becomes transparent black. The images themselves are not premultiplied
before or after.

`convolve_image` applies the kernel to all four channels alike, as raylib
does. A kernel that sums to 0, such as an edge filter, makes an opaque image
transparent. Convert to a format without alpha to see the result. Call
`premultiply_alpha` first if hidden colors must not count.

## Limits

An image can hold `MAX_IMAGE_BYTES`. Rotation and blur also need the image to
fit that limit as `RGBA32F`, which allows 134217727 pixels. For mip levels the
second level must fit it. A NaN or infinite
pixel in a float format affects only the pixels within reach of the filter.

## Differences from raylib

- raylib drops fractions and often converts to 8 bits between steps. Its
  8-bit results are usually the same or 1 lower, and up to 2 lower in gray
  formats. After a blur they are up to 3 lower in the compared images.
- A linear gradient at other angles than 0 and 90 degrees misses its end
  colors in raylib. At 180 degrees an image of 3 rows stops halfway.
- raylib samples `ImageRotate` at pixel corners. A rotation by 90 or 180
  degrees loses a row or column and leaves a blank one. It also blends bytes,
  which breaks formats with more than 8 bits per channel or packed channels.
- raylib lets hidden colors bleed when it resizes `GRAY_ALPHA8`.
- `ImageResizeNN` adds up a rounded step. In images wider or higher than 256
  pixels some columns and rows can come from the next source pixel.
- `ImageMipmaps` blanks smaller levels that were already stored. Other raylib
  edits keep a level count that no longer matches the pixels.
- `ImageColorReplace` changes gray float formats and formats with alpha to
  RGBA8. `ImageAlphaMask` changes every format except `GRAY8` to RGBA8.
- `ImageColorBrightness` gives 1 instead of 0 for channels below black.
- `ImageAlphaClear` writes wrong colors to `R4G4B4A4` and `R5G5B5A1` and
  ignores formats without alpha. Here those pixels have an alpha of 1, so only
  a threshold of 1 or more clears them. In `GRAY_ALPHA8` raylib stores the red
  of the color. Here it is the gray value.
- `ImageDither` cuts off bits instead of rounding, which brightens the image
  by about 2 to 6 of 255. It sets the one-bit alpha from 128 up. Here it is
  above 50, as in `convert_image`. Other bit depths give raylib an image
  without a valid format. Here they are an error.
- `ImageResizeCanvas` ignores the offset if the size stays the same. It writes
  outside its memory if the image lies fully outside the canvas.
- `ImageBlurGaussian` reads outside the image if the blur is larger than it.

[Color guide](colors.md) · [Random values](random.md) ·
[Editing scenario](../../verification/scenarios/image-editing.md)
