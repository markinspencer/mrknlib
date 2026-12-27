# Verify image generation and editing on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [pattern](../fixtures/image_patterns.jai),
[shape](../fixtures/image_shape.jai) and [effect](../fixtures/image_effects.jai)
fixtures from the project root in PowerShell. They share the
[support file](../fixtures/image_editing/support.jai), import the raylib 6.2
library bundled with Jacket and need no window.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    foreach ($name in 'image_patterns', 'image_shape', 'image_effects') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & ".\build\$name.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
```

Expect one line per group of checks, then `PASS image patterns`,
`PASS image shape` and `PASS image effects`. Each program exits with code `0`
on success. The first mismatch prints `FAIL` with the values and exits with
code `1`.

The [guide](../../modules/mrknlib/image-editing.md) defines each call.

## Check generated images

Values are red channels in rows from the top, from black to white.

| Image | Expected | Reason |
| --- | --- | --- |
| Gradient, 5 by 3, angle 0 | Rows of 0, 128, 255 | 127.5 rounds up |
| Gradient, 5 by 2, angle 90 | 0, 64, 128, 191, 255 | Steps of 63.75 |
| Gradient, 3 by 2, angle 45 | 0, 85, 170 and 85, 170, 255 | Pixel `x + y` of 3 |
| Gradient, 1 by 1, and 1 by 3 at 90 | 128 | No length to blend over |
| Radial, 5 by 4 | Row 2 is 255, 191, 64, 64, 191 | Distance 0.5 / 2 is 0.25 |
| Radial, density 0.5 | Row 2 is 255, 128, 0, 0, 128 | (0.75 - 0.5) / 0.5 |
| Square, 5 by 4 | Row 2 is 255, 153, 51, 51, 153 | Distance 0.5 / 2.5 is 0.2 |
| Checks, 5 by 3, fields of 2 by 1 | Red, red, blue, blue, red, then swapped | |
| Cellular, fields of 4 with points at their corners | First row 0, 64, 128, 192, 255 | Distance × 256 / 4 |
| Perlin noise at whole coordinates | 128 | The noise is 0 there |

- White noise with a factor of 0 is black and with 1 is white. A factor of 0.3
  on 20000 pixels must give 5675 to 6325 white pixels, 5 standard deviations.
  The same seed must give the same bytes. A passed generator must leave the
  shared one unchanged.
- Offsets must move the noise by whole pixels. Scales up to the largest
  `float32` and offsets at both ends of `s32` must work.
- NaN and infinite scales, a density or factor outside 0 to 1, fields below 1
  and bad sizes must fail before anything is allocated.

## Check shapes

The test image is 3 by 2 with the grays 10, 20, 30 and 40, 50, 60.

| Edit | Expected rows |
| --- | --- |
| Region (0.9, 1.9, 2.9, 1.5) | 40, 50 |
| Crop (-1, 1, 3, 9) | 40, 50 |
| Crop (-0.5, 0, 2, 1) | 10 |
| Canvas of 2 by 3 at -2, -1, white | 60, 255 / 255, 255 / 255, 255 |
| Canvas of 3 by 2 at 1, 0, white | 255, 10, 20 / 255, 40, 50 |
| Left and right flipped | 30, 20, 10 / 60, 50, 40 |
| Turned clockwise | 40, 10 / 50, 20 / 60, 30 |
| Turned counterclockwise | 30, 60 / 20, 50 / 10, 40 |

Rectangles outside the image, narrower than one whole pixel, or with NaN or
infinity must fail. Flips, turns there and back, and four turns must restore
every byte in every format. `image_rotate` by -450 to 450 degrees in steps of 90
must give the bytes of as many calls of `image_rotate_cw` or `image_rotate_ccw`.

Alphas of 51, 102 and 255 on a clear 5 by 4 image have the borders
(1, 1, 2, 2) at 0, (1, 2, 2, 1) at 0.2 and (2, 2, 1, 1) at 0.4. A threshold
of 1 leaves nothing. It must give an empty border without an error, and
`image_alpha_crop` must keep the image.

The Catmull-Rom and Mitchell formulas give these exact weights.

| Resize | Expected | Weights |
| --- | --- | --- |
| 100, 228 to 4 | 91, 126, 202, 237 | -0.0703125 and 0.203125 of the difference |
| 50, 50, 50, 250 to 2 | 46, 150 | -0.0191 and 0.5 |
| 50, 250, 50, 50 to 2 | 128, 76 | 0.3911 and 0.1280 |
| 10, 20, 30, 40, 50 to 2 | 18, 42 | 18.40 and 41.60 |
| Mip levels of 10, 10, 50, 130 | 13, 86, then 49 | 49.24. Rounding each level gives 50. |
| 10 to 50 to 2 and to 7, nearest | 10, 30 and 10, 10, 20, 30, 30, 40, 50 | `x × 5 / 2` and `x × 5 / 7`, rounded down |

- The same weights in rows and columns must hold in all 13 formats. Float
  formats must keep -0.0703 and 1.0703. A black and white edge turned by
  30 degrees must give 0, 0.6830, 0.3170 and 1.
- Plain images must stay plain from 1 by 1 to 3000 by 2, from 1000 by 3 to
  1 by 1 and for 1 by N and N by 1.
- Red next to clear blue must stay red in every pixel that can be seen after
  growing, shrinking and rotating.
- A white float image with one clear pixel of infinity or NaN must stay white in
  every pixel that can be seen after resizing, rotating, blurring and in every
  mip level.
- Pixels of 20 and 200 in turn, 8,500,001 in a row or a column, must each appear
  twice after `image_resize_nn` to twice the length.
- A NaN must stay within the reach of the filter. It must not cross to other
  rows or columns of an axis that keeps its size.
- A rotated ramp `10 + 2x + 3y` must be within 0.51 of the exact plane, taken
  at pixel centers.

## Check effects

| Edit of (200, 100, 50, 128) | Expected | Reason |
| --- | --- | --- |
| Premultiply | (100, 50, 25, 128) | 100.4, 50.2, 25.1 |
| Tint (128, 255, 0, 128) | (100, 100, 0, 64) | 100.4, 100, 0, 64.3 |
| Invert | (55, 155, 205, 128) | |
| Contrast 50 | (255, 66, 0, 128) | (100 - 127.5) × 2.25 + 127.5 is 65.6 |
| Brightness 51 | (251, 151, 101, 128) | 100 + 51 |
| Brightness -128 | (72, 0, 0, 128) | 200 - 128 |

All 256 values of a channel at 16 amounts, including ones outside the range,
must equal `color_contrast` with a hundredth of the amount, and the channel plus
the brightness, limited to 0 and 255. The same edits on
`UNCOMPRESSED_R32G32B32A32` may differ by 1.

Kernels on the 3 by 2 image:

| Kernel | Expected rows |
| --- | --- |
| First of 9 values | 10, 10, 20 / 10, 10, 20 |
| Sixth of 9 values | 20, 30, 30 / 50, 60, 60 |
| First of 4 values | 10, 10, 20 / 10, 10, 20 |
| Last of 4 values | Unchanged |
| Nine times 1/9 | 23, 30, 37 / 33, 40, 47 |
| Last of 49 values | All 60 |
| 9, and -1 | 90, 180, 255 / 255, 255, 255, and all 0 |

An edge kernel that sums to 0 must make an opaque `UNCOMPRESSED_R8G8B8A8` image
clear and keep an `UNCOMPRESSED_R8G8B8` image visible. Kernels of 0, 2, 3, 5 and 8 values, NaN and infinity
must fail.

Exact fractions give the blurs. 0, 0, 0, 0, 240, 0 with radius 1 becomes
4, 12, 31, 56, 79, 89. A radius of 0 changes nothing. A radius as wide as the
image or 2147483647 gives the average, 35. Grays 200, 100, 50 with alphas 255,
51, 0 become 179, 177, 175 with alphas 103, 95, 87. A plain image must stay
plain in every format.

Six pixels of gray 110 dithered to 4 bits per channel must be steps 6, 7, 6 and
7, 6, 7. The total of each channel over 3072 pixels must move less than 64
steps. Dithering twice must change nothing. Eight other sets of bits, such as
8 8 8 8, 5 5 5 0 and 6 5 5 0, must fail.

A 2 by 2 image of opaque gray 100 with two mip levels, brightened by 51, must keep
one level of opaque gray 151. After `image_mipmaps` the 1 by 1 level must be opaque
gray 151 too.

Masks must take the brightness 255, 0, 76, 150, 29, 77 of white, black, red,
green, blue and gray, whatever their alpha. Each format must change as the
guide states.

## Check failures and ownership

The shape and effect fixtures run 24 edits through the same checks.

- Each edit must work on an image with four mip levels in all 13 formats and
  leave one level and one allocation. It must use only the allocator that is
  stored in the image.
- A borrowed level must be changed in place, with its smaller neighbors
  untouched, or give an error and stay the same.
- A crop to the whole image, a trim without a transparent edge, a full turn, a
  rotation by 0 and a resize to the same size must succeed on a borrowed image,
  leave one level in it and change no byte of its parent.
- A compressed image, an empty image, bad sizes, an unknown format, a wrong
  pixel count, too many levels and a null pointer must fail without an
  allocation or a change.
- The check refuses each allocation of each edit in turn, 41 in total. The
  image must keep its fields and bytes, and nothing may leak.

## Compare with raylib

| raylib call | Values | Allowed | Observed |
| --- | ---: | --- | --- |
| `GenImageGradientLinear` at 0 and 90 degrees | 267752 | -1 to 1 | 0 to 1 |
| `GenImageGradientLinear` at 7 other angles | 937132 | 510 / (shorter side + 1) + 2 | -12 to 14 |
| `GenImageGradientRadial`, `GenImageGradientSquare` | 803256 | 0 to 1 | 0 to 1 |
| `GenImageChecked` | 133876 | None | None |
| `GenImageWhiteNoise` with raylib's generator | 45872 | None | None |
| `GenImagePerlinNoise` | 383184 | 0 to 1 | 0 to 1 |
| `GenImageCellular` with raylib's generator | 100800 | 0 to 1 | 0 to 1 |
| `ImageFromImage`, `ImageCrop`, `ImageResizeCanvas`, `ImageToPOT`, `ImageAlphaCrop`, flips and quarter turns, 13 formats | 1884288 | None | None |
| `GetImageAlphaBorder` | 39 borders | None | None |
| `ImageResize`, opaque | 413400 | -1 to 1 | 21 differ by 1 |
| `ImageResize`, visible pixels with alpha | 164679 | -1 to 1 | 20 differ by 1 |
| `ImageResizeNN` | 413400 | 0 to 1 | 3938 higher |
| `ImageMipmaps` | 31310 | -2 to 2 | 128 differ by 1 |
| `ImageColorGrayscale`, `ImageColorInvert`, `ImageColorReplace`, `ImageAlphaMask` | 91744 | 0 to 1 | 0 to 1 |
| `ImageColorTint`, `ImageColorContrast`, `ImageAlphaPremultiply`, `ImageKernelConvolution` | 372710 | 0 to 1, gray 0 to 2 | 0 to 2 |
| `ImageColorBrightness` | 143350 | -1 to 1 | -1 to 1 |
| `ImageAlphaClear` | 68808 | None | None |
| `ImageBlurGaussian`, opaque | 25803 | 0 to 5 | 0 to 3 |
| `ImageBlurGaussian`, alpha | 8601 | 0 to 4 | 0 to 3 |
| `ImageBlurGaussian`, color times alpha | 8601 | 0 to 5 | 0 to 3 |
| `ImageDither`, 3 formats | 3072 pixels each | 2.5 steps | 1 to 2 steps |

A positive difference means a higher value here. raylib drops the fraction
where these calls round, and it does so twice for gray formats. A blur drops
it after each of its four passes. The color edits use the four formats with
8 bits per channel, because raylib reduces the others to 8 bits first.

raylib's `ImageRotate` samples half a pixel away, so its pixels are not
compared directly. Its sizes must match. Its ramp must be within 1.01 of the
plane taken at pixel corners, which confirms the cause. After 180 degrees it
leaves blank pixels in the 41 by 23 ramp, and `image_rotate` leaves none.

raylib's dithered red averages 2.2 of 255 too high in the 5-bit formats and
6.2 in the 4-bit format. Here the average must be within 0.05.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the programs exit,
remove only the files this run created in `build/`.
