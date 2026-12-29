# Make and edit images

These calls make and change an [`Image`](pixels.md) in memory. They need no
window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := gen_image_gradient_linear(6, 4, 90, RED, BLUE);
    if error { print("%\n", error); return; }
    defer unload_image(image);

    image_crop(*image, .{1, 0, 4, 3});
    image_rotate_cw(*image);
    image_color_brightness(*image, 50);
    print("% by %, first pixel %\n", image.width, image.height, get_image_color(image, 0, 0));
}
```

This prints `3 by 4, first pixel {234, 107, 142, 255}`.

## Make an image

| raylib | Jai |
| --- | --- |
| `GenImageColor` | `image, error := gen_image_color(width, height, color);` |
| `GenImageGradientLinear` | `image, error := gen_image_gradient_linear(width, height, direction, start, end);` |
| `GenImageGradientRadial` | `image, error := gen_image_gradient_radial(width, height, density, inner, outer);` |
| `GenImageGradientSquare` | `image, error := gen_image_gradient_square(width, height, density, inner, outer);` |
| `GenImageChecked` | `image, error := gen_image_checked(width, height, checks_x, checks_y, col1, col2);` |
| `GenImageWhiteNoise` | `image, error := gen_image_white_noise(width, height, factor);` |
| `GenImagePerlinNoise` | `image, error := gen_image_perlin_noise(width, height, offset_x, offset_y, scale);` |
| `GenImageCellular` | `image, error := gen_image_cellular(width, height, tile_size);` |
| `GenImageText` | `image, error := gen_image_text(width, height, text);` |

Free each image with `unload_image(image)`.

- **Linear gradient.** `direction` is in whole degrees. At 0 the colors run from
  top to bottom, at 90 from left to right.
- **Radial and square gradient.** `density` goes from 0 to 1. The inner color
  fills that part of the way to the edge before it fades. At 1 the edge is hard.
- **Checked.** `checks_x` and `checks_y` are the size of one field in pixels.
- **White noise.** `factor` is the chance of a white pixel, from 0 to 1.
- **Perlin noise.** The same arguments always give the same picture. `scale` is
  the number of waves along the shorter side. The offsets move the view.
- **Cellular.** A pixel is brighter the further it is from the nearest point.
  Each field of `tile_size` pixels has one point.
- **Text as bytes.** Each byte of the text becomes one gray pixel, and the rest stays
  black. To see letters, use [`image_text`](image-painting.md#write-text).

White noise and cells use `get_random_value`. Call `set_random_seed` first to get
the same picture again. To use a generator of your own, pass it as the last
argument: `gen_image_white_noise(64, 64, 0.5, my_random_value)`. It takes the
lowest and the highest value and returns one between them:
`my_random_value :: (low: int, high: int) -> s32`.

## Change an image

Every call below takes the address of an image and returns `ok, error`. If it
fails, the image stays as it was.

### Size and direction

| raylib | Jai |
| --- | --- |
| `ImageFromImage` | `part, error := image_from_image(image, rec);` |
| `ImageCrop` | `image_crop(*image, crop);` |
| `ImageResize` | `image_resize(*image, new_width, new_height);` |
| `ImageResizeNN` | `image_resize_nn(*image, new_width, new_height);` |
| `ImageResizeCanvas` | `image_resize_canvas(*image, new_width, new_height, offset_x, offset_y, fill);` |
| `ImageToPOT` | `image_to_pot(*image, fill);` |
| `ImageFlipVertical`, `ImageFlipHorizontal` | `image_flip_vertical(*image);`, `image_flip_horizontal(*image);` |
| `ImageRotate` | `image_rotate(*image, degrees);` |
| `ImageRotateCW`, `ImageRotateCCW` | `image_rotate_cw(*image);`, `image_rotate_ccw(*image);` |
| `ImageMipmaps` | `image_mipmaps(*image);` |
| `GetImageAlphaBorder` | `border, error := get_image_alpha_border(image, threshold);` |
| `ImageAlphaCrop` | `image_alpha_crop(*image, threshold);` |

- `image_resize` is smooth. `image_resize_nn` copies the nearest pixel and never
  makes a new color, which suits pixel art.
- `image_resize_canvas` puts the picture on a larger or smaller sheet. A negative
  offset cuts off the left or the top. `image_to_pot` makes both sides a power of
  two. Both fill with `BLANK` if you leave `fill` out.
- `image_rotate` takes whole degrees, clockwise. The image grows to hold the
  turned picture, and the corners become transparent. Multiples of 90 degrees
  only move pixels.
- `image_crop` ignores the part of `crop` outside the image. `image_from_image`
  returns an error if `rec` reaches outside.
- `get_image_alpha_border` returns the smallest rectangle around all pixels with
  an alpha above `threshold`, which goes from 0 to 1 and is 0 if you leave it
  out. `image_alpha_crop` cuts the image to it. If no pixel is visible, the
  rectangle is empty and the image stays as it is.
- `image_mipmaps` adds all smaller sizes, down to 1 by 1. Call it last, because
  every other edit drops them again. `load_texture_from_image` takes them along.
  They are as smooth as with `image_resize`, so their colors differ a little from
  those of `gen_texture_mipmaps`, which are
  [averages](textures.md#smaller-levels).

### Colors and alpha

| raylib | Jai |
| --- | --- |
| `ImageColorTint` | `image_color_tint(*image, color);` |
| `ImageColorInvert` | `image_color_invert(*image);` |
| `ImageColorGrayscale` | `image_color_grayscale(*image);` |
| `ImageColorContrast` | `image_color_contrast(*image, contrast);` |
| `ImageColorBrightness` | `image_color_brightness(*image, brightness);` |
| `ImageColorReplace` | `image_color_replace(*image, color, replace);` |
| `ImageAlphaClear` | `image_alpha_clear(*image, color, threshold);` |
| `ImageAlphaMask` | `image_alpha_mask(*image, alpha_mask);` |
| `ImageAlphaPremultiply` | `image_alpha_premultiply(*image);` |
| `ImageBlurGaussian` | `image_blur_gaussian(*image, blur_size);` |
| `ImageKernelConvolution` | `image_kernel_convolution(*image, kernel);` |
| `ImageDither` | `image_dither(*image, r_bpp, g_bpp, b_bpp, a_bpp);` |

- `contrast` goes from -100 to 100. `brightness` goes from -255 to 255 and is
  added to red, green and blue. This is not the same as
  [`color_brightness`](colors.md), which moves a color towards black or white.
- `image_color_grayscale` changes the format to `UNCOMPRESSED_GRAYSCALE`.
- `image_color_replace` changes only pixels that have exactly `color`, with the
  same alpha.
- `image_alpha_clear` writes `color` to all pixels with an alpha up to
  `threshold`.
- `image_alpha_mask` takes the brightness of `alpha_mask` as the new alpha. The
  mask must have the size of the image. An image without alpha changes to a
  format that has it.
- `blur_size` is the reach in pixels.
- `kernel` is a square of numbers, row by row, for example 9 numbers for 3 by 3:

```jai
edges := float32.[-1, -1, -1,
                  -1,  8, -1,
                  -1, -1, -1];
image_kernel_convolution(*image, edges);
```

  The kernel counts for all four channels. The numbers above add up to 0, so an
  opaque image becomes transparent. Convert it to `.UNCOMPRESSED_R8G8B8` first.
- `image_dither` stores fewer bits per channel and hides the steps. It takes
  5 6 5 0, 5 5 5 1 or 4 4 4 4 bits and changes the format to match.

## Good to know

- All 13 uncompressed formats work. An edit keeps the format if nothing else is
  said above. Compressed images give an error.
- Results are calculated with fractions and rounded once at the end.
- Resizing, turning and blurring weigh each color by its alpha. The color of an
  invisible pixel never shows.
- Edits use the largest size and the first frame, and drop the rest. `image_format`,
  `image_mipmaps` and `image_color_grayscale` keep all sizes.
- An image that borrows its pixels, such as one from `image_level`, can be
  flipped and recolored. Edits that need new pixels return an error.

## Differences from raylib

- raylib drops fractions and often rounds to 8 bits between steps. Its colors
  are usually the same or one lower.
- A linear gradient at other angles than 0 and 90 degrees misses its end colors
  in raylib.
- `ImageRotate` loses a row or column at 90 and 180 degrees, and mixes the bytes
  of formats with other than 8 bits per channel. At other angles the corners can
  differ by a pixel, because `image_rotate` works from the centers of the pixels.
- `image_resize_nn` copies the exact source pixel. raylib counts in rounded steps
  and can be one further. From 59 to 265 pixels, pixel 256 comes from pixel 56
  here and from 57 there.
- `gen_image_white_noise` uses `factor` as it is. raylib cuts it to whole percent.
- `ImageColorBrightness` gives 1 instead of 0 for a channel that falls below 0.
- `ImageColorReplace` and `ImageAlphaMask` change the format to
  `UNCOMPRESSED_R8G8B8A8` in more cases.
- `ImageDither` cuts bits off, which brightens the image a little. For other
  numbers of bits it leaves an image without a valid format. Here that is an
  error.
- `ImageResizeCanvas` ignores the offset if the size stays the same.
- raylib ignores many wrong arguments. Here they give an error.

[Images in memory](pixels.md) · [Colors](colors.md) · [Random numbers](random.md) ·
[Editing scenario](../../verification/scenarios/image-editing.md)
