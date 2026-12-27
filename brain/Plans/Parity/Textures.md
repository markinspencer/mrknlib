# Images, textures, and colors

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#textures) · [Texture API](../../../modules/mrknlib/README.md#textures) · [Image guide](../../../modules/mrknlib/pixels.md) · [Color guide](../../../modules/mrknlib/colors.md) · [Both renderers](../../../verification/scenarios/drawing.md)

[R2](../Release-2.md) plans PNG and JPEG file loading and per-draw mesh filtering.
R4 covers the wider image and texture API. Image text targets R5. Cubemaps target R6.
These checks describe expected results for parity review.

A CPU image owns editable pixels. A Jai `Texture` refers to GPU storage.
[Shapes](Shapes.md) and `draw_text` draw into a window or render target.
Neither edits a CPU image. The calls that start with `paint_` do.

## CPU image input and output

A round-trip check saves a 3 by 2 PNG with different colors in each corner.
Both file and memory loads preserve dimensions, orientation, and alpha. Truncated input fails without a usable image.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadImage` | Partial | R4 | `load_image(path)` decodes PNG, JPEG, BMP, QOI, PNM, GIF, TGA, PSD, PIC, HDR and DDS. [PEP, KTX, ASTC, PKM and PVR](Support.md#files-and-codecs) wait for R8. |
| `LoadImageRaw` | Mapped | R4 | `load_raw_image(path, width, height, format, header_size)` returns an error if the header and pixels do not fit the file. |
| `LoadImageAnim` | Partial | R4 | `load_image_animation(path)` returns full RGBA8 GIF frames and delays in seconds. A still keeps its decoded format with zero delay. The five R8 formats listed under `LoadImage` are unavailable. |
| `LoadImageAnimFromMemory` | Partial | R4 | `decode_image_animation(bytes, file_type)` returns the same frames and delays from memory. The five R8 formats listed under `LoadImage` are unavailable. |
| `LoadImageFromMemory` | Partial | R4 | `decode_image(bytes, file_type)` needs the type only for TGA. It lacks the five R8 formats listed under `LoadImage`. |
| `LoadImageFromTexture` | Missing | R4 | Read a GPU texture into a CPU image. Current fixtures rely on backend readback outside the public API. |
| `LoadImageFromScreen` | Missing | R4 | Capture the current screen pixels as a CPU image. |
| `IsImageValid` | Mapped | R4 | `image_is_valid(image)` checks the size, format, mip levels and pixel count. |
| `UnloadImage` | Mapped | R4 | `release_image(*image)` frees the pixels with the allocator that made them and resets the image. |
| `ExportImage` | Mapped | R4 | `export_image(path, image)` writes PNG, BMP, TGA, JPEG, QOI or raw bytes and reports failures. |
| `ExportImageToMemory` | Mapped | R4 | `encode_image(image, file_type)` returns owned bytes in every format that `export_image` writes. |
| `ExportImageAsCode` | Mapped | R4 | `export_image_code(path, image, name)` writes a Jai constant with every mip level. |

## Image generation

A checkerboard check uses cells two pixels wide and one pixel high.
The first row begins with two pixels of the first color, then two of the second. The next row swaps colors.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GenImageColor` | Mapped | R4 | `create_image(width, height, color)` fills every pixel. It also takes a format and mip levels. |
| `GenImageGradientLinear` | Mapped | R4 | `gradient_image(width, height, angle, start, end)` takes radians, with zero from top to bottom. |
| `GenImageGradientRadial` | Mapped | R4 | `radial_gradient_image(width, height, solid_share, inner, outer)` fades from the center to the shorter side. |
| `GenImageGradientSquare` | Mapped | R4 | `square_gradient_image(width, height, solid_share, inner, outer)` fades in square bands. |
| `GenImageChecked` | Mapped | R4 | `checked_image(width, height, cell_width, cell_height, first, second)` alternates two colors. |
| `GenImageWhiteNoise` | Mapped | R4 | `white_noise_image(width, height, white_share)` draws from `random_value` or a passed generator. |
| `GenImagePerlinNoise` | Mapped | R4 | `perlin_noise_image(width, height, scale, offset_x, offset_y)` gives raylib's pattern. |
| `GenImageCellular` | Mapped | R4 | `cellular_image(width, height, cell_size)` draws its points from `random_value` or a passed generator. |
| `GenImageText` | Missing | R5 | Map text data to grayscale pixels in an image of the requested dimensions. |

## Copies, formats, and alpha

A copy check trims a transparent border from a duplicate of a 3 by 3 image, leaving one opaque pixel.
The original still measures 3 by 3. Premultiplying RGBA (255, 0, 0, 85) gives (85, 0, 0, 85).

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageCopy` | Mapped | R4 | `copy_image(image)` returns independent pixels with every mip level. |
| `ImageFromImage` | Mapped | R4 | `image_region(image, rectangle)` returns an independent copy of a region inside the image. |
| `ImageFromChannel` | Mapped | R4 | `image_from_channel(image, .RED)` returns an 8-bit gray image. A missing alpha is opaque. |
| `ImageText` | Missing | R5 | Rasterize text in the default font into a new image. |
| `ImageTextEx` | Missing | R5 | Rasterize a chosen font with size, spacing, and tint into a new image. |
| `ImageFormat` | Mapped | R4 | `convert_image(*image, format)` converts between the 13 uncompressed formats and keeps every stored mip level. Compressed pixels give an error. |
| `ImageToPOT` | Mapped | R4 | `pad_to_power_of_two(*image, fill)` adds pixels on the right and bottom. |
| `ImageCrop` | Mapped | R4 | `crop_image(*image, rectangle)` clips the rectangle to the image and keeps that part. |
| `ImageAlphaCrop` | Mapped | R4 | `trim_transparent(*image, threshold)` cuts to the pixels above the alpha threshold. |
| `ImageAlphaClear` | Mapped | R4 | `clear_transparent(*image, color, threshold)` overwrites pixels at or below the alpha threshold. |
| `ImageAlphaMask` | Mapped | R4 | `mask_alpha(*image, mask)` sets alpha from the brightness of an image of the same size. |
| `ImageAlphaPremultiply` | Mapped | R4 | `premultiply_alpha(*image)` multiplies red, green and blue by alpha. |

## Filtering, resizing, and rotation

A rotation check starts with a 3 by 2 image. A clockwise quarter turn gives a 2 by 3 image
with the original top-left pixel at the top right. The reverse turn restores every byte.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageBlurGaussian` | Mapped | R4 | `blur_image(*image, radius)` applies four box filters each way, weighted by alpha. |
| `ImageKernelConvolution` | Mapped | R4 | `convolve_image(*image, kernel)` applies a square kernel to all four channels. |
| `ImageResize` | Mapped | R4 | `resize_image(*image, width, height)` grows with Catmull-Rom and shrinks with Mitchell. |
| `ImageResizeNN` | Mapped | R4 | `resize_image(*image, width, height, .NEAREST)` copies the nearest source pixels. |
| `ImageResizeCanvas` | Mapped | R4 | `resize_canvas(*image, width, height, x, y, fill)` moves the image on a new canvas and clips it. |
| `ImageMipmaps` | Mapped | R4 | After editing the owning image, `done, error := build_mip_levels(*image);` rebuilds the smaller levels from the edited base down to 1 by 1. |
| `ImageDither` | Mapped | R4 | `dither_image(*image, format)` diffuses errors to `R5G6B5`, `R5G5B5A1` or `R4G4B4A4`. Other targets give an error. |
| `ImageFlipVertical` | Mapped | R4 | `flip_image(*image, .TOP_BOTTOM)` reverses the rows. |
| `ImageFlipHorizontal` | Mapped | R4 | `flip_image(*image, .LEFT_RIGHT)` reverses each row. |
| `ImageRotate` | Mapped | R4 | `rotate_image(*image, clockwise_angle)` takes radians and grows the image to hold the result. |
| `ImageRotateCW` | Mapped | R4 | `turn_image(*image)` turns a quarter clockwise. |
| `ImageRotateCCW` | Mapped | R4 | `turn_image(*image, -1)` turns a quarter counterclockwise. |

## Color edits and inspection

A palette check uses three opaque pixels in the order red, blue, red. With capacity four,
the palette holds two colors. The pixel array still holds three entries in the original order.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageColorTint` | Mapped | R4 | `tint_image(*image, tint)` multiplies every channel by the tint. |
| `ImageColorInvert` | Mapped | R4 | `invert_image(*image)` inverts red, green and blue. |
| `ImageColorGrayscale` | Mapped | R4 | `convert_image(*image, .GRAY8)` reduces each color to its brightness. |
| `ImageColorContrast` | Mapped | R4 | `adjust_image_contrast(*image, amount)` takes -1 to 1, which is raylib's value divided by 100. |
| `ImageColorBrightness` | Partial | R4 | The [step example](../../../modules/mrknlib/image-editing.md#change-the-pixels) adds to RGB and drops smaller mip levels. Below black, byte channels clamp to 0 where raylib gives 1. `adjust_image_brightness` follows `ColorBrightness`. |
| `ImageColorReplace` | Mapped | R4 | `replace_image_color(*image, color, replacement)` changes only exact matches and keeps the format. |
| `LoadImageColors` | Mapped | R4 | `image_colors(image)` returns an owned `[] Color` with one entry per pixel. |
| `LoadImagePalette` | Mapped | R4 | `image_palette(image, limit)` returns the distinct visible colors in order and reports whether the palette is complete. |
| `UnloadImageColors` | Mapped | R4 | `array_free(colors)` from `Basic` frees the array. |
| `UnloadImagePalette` | Mapped | R4 | `array_free(palette)` from `Basic` frees the array. |
| `GetImageAlphaBorder` | Mapped | R4 | `image_alpha_border(image, threshold)` returns the rectangle of visible pixels, or an error if there are none. |
| `GetImageColor` | Mapped | R4 | `read_pixel(image, x, y)` returns the color and `ok`. A position outside gives `false`. |

## CPU pixels, lines, and triangles

A clipping check draws a horizontal line from (-2, 1) to (6, 1) on a 4 by 3 image.
All four pixels in the middle row change. Both neighboring rows keep their original bytes.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageClearBackground` | Mapped | R4 | `clear_image(*image, color)` fills every pixel in all 13 uncompressed formats. |
| `ImageDrawPixel` | Mapped | R4 | `paint_pixel(*image, x, y, color)` leaves out a position outside the image. |
| `ImageDrawPixelV` | Mapped | R4 | `paint_pixel(*image, position, color)` drops the fractions. |
| `ImageDrawLine` | Mapped | R4 | `paint_line(*image, start, end, color)` paints both ends and clips a line of any length. |
| `ImageDrawLineV` | Mapped | R4 | `paint_line(*image, start, end, color)` rounds both ends to the nearest pixel. |
| `ImageDrawLineEx` | Mapped | R4 | `paint_line(*image, start, end, color, thickness = 3)` takes the width in pixels. |
| `ImageDrawLineStrip` | Mapped | R4 | `paint_line_strip(*image, points, color)` connects the points and does not close the path. |
| `ImageDrawTriangle` | Mapped | R4 | `paint_triangle(*image, a, b, c, color)` includes the edges and accepts either corner order. |
| `ImageDrawTriangleGradient` | Mapped | R4 | `paint_triangle(*image, a, b, c, a_color, b_color, c_color)` gives each corner its exact color. |
| `ImageDrawTriangleLines` | Mapped | R4 | `paint_triangle_lines(*image, a, b, c, color)` leaves the interior unchanged. |
| `ImageDrawTriangleFan` | Mapped | R4 | `paint_triangle_fan(*image, points, color)` shares the first point. |
| `ImageDrawTriangleStrip` | Mapped | R4 | `paint_triangle_strip(*image, points, color)` fills each three successive points. |

## CPU rectangles and circles

A border check draws a 1-pixel outline around a 7 by 7 rectangle on a transparent image.
The border takes the stroke color and the center remains transparent.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageDrawRectangle` | Mapped | R4 | `paint_rectangle(*image, .{x, y, width, height}, color)` clips at every edge. |
| `ImageDrawRectangleV` | Mapped | R4 | `paint_rectangle(*image, .{position.x, position.y, size.x, size.y}, color)` drops the fractions. A negative fraction cuts the size as in `ImageDrawRectangleRec`. |
| `ImageDrawRectangleRec` | Mapped | R4 | `paint_rectangle(*image, rectangle, color)` drops the fractions of the position and size. |
| `ImageDrawRectanglePro` | Mapped | R4 | `paint_rectangle(*image, rectangle, color, radians, origin)` covers the pixels whose centers are inside. |
| `ImageDrawRectangleLines` | Mapped | R4 | `paint_rectangle_lines(*image, rectangle, color)` paints a border of one pixel. |
| `ImageDrawRectangleLinesEx` | Mapped | R4 | `paint_rectangle_lines(*image, rectangle, color, thickness = 2)` keeps the border inside the rectangle. |
| `ImageDrawRectangleGradientEx` | Mapped | R4 | `paint_rectangle(*image, rectangle, top_left, bottom_left, bottom_right, top_right)` keeps raylib's color order. |
| `ImageDrawCircle` | Mapped | R4 | `paint_circle(*image, center, radius, color)` covers the same pixels as raylib. |
| `ImageDrawCircleV` | Mapped | R4 | `paint_circle(*image, center, radius, color)` drops the fractions of the center. |
| `ImageDrawCircleLines` | Mapped | R4 | `paint_circle_lines(*image, center, radius, color)` covers the same pixels as raylib. |
| `ImageDrawCircleLinesV` | Mapped | R4 | `paint_circle_lines(*image, center, radius, color)` drops the fractions of the center. |
| `ImageDrawCircleGradient` | Mapped | R4 | `paint_circle(*image, center, radius, inner, outer)` blends from the center to the edge. |

## CPU image and text composition

A check rotates a horizontal pair of opaque cells from a bordered atlas by a quarter turn.
The cells form a column in the destination. The border color stays out of the result.
The [painting guide](../../../modules/mrknlib/image-painting.md) lists the differences from raylib.
The [painting checks](../../../verification/scenarios/image-painting.md) cover these cases and compare every call with raylib.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageDrawImage` | Mapped | R4 | `paint_image(*image, source, .{x, y}, tint)` blends with straight alpha between any uncompressed formats. |
| `ImageDrawImageEx` | Mapped | R4 | `paint_image(*image, source, position, tint, scale, radians)` takes the nearest source pixel. |
| `ImageDrawImageRec` | Mapped | R4 | `paint_image(*image, source, region, .{x, y, region.width, region.height}, tint)` clips the region and the destination. |
| `ImageDrawImagePro` | Mapped | R4 | `paint_image(*image, source, region, destination, tint, radians, origin)` fits, turns and tints a region with the nearest source pixels. [`paint_smoothed`](../../../modules/mrknlib/image-painting.md#images) smooths a scaled region, as raylib does. |
| `ImageDrawText` | Missing | R5 | Write default-font glyphs into existing pixels at an integer position. |
| `ImageDrawTextEx` | Missing | R5 | Write glyphs from the selected font with a specified size, spacing, and tint. |
| `ImageDrawTextPro` | Missing | R5 | Rotate the text around a local origin when blending glyphs into the image. |

## GPU textures and render targets

The [upload checks](../../../verification/scenarios/textures.md) compare all 24 bytes of a 3 by 2 RGBA texture after the caller overwrites its input.
The [target checks](../../../verification/scenarios/targets.md) cover release before presentation. Queued draws keep their pixels while new draws reject the stale handle.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadTexture` | Partial | R4 | [`load_texture`](../../../modules/mrknlib/images.md) accepts uncompressed 24-bit and 32-bit Windows BMP. [#74](https://github.com/markinspencer/mrknlib/issues/74) adds PNG and 8-bit Huffman JPEG within the documented limits. The [external image sample](../../../examples/external/images/main.jai) draws both new formats. The [R2 file checks](../../../verification/scenarios/image-formats.md) cover 8-bit RGBA PNG and baseline 4:4:4 color JPEG on both renderers, alongside BMP and raw RGBA stride coverage. Remaining formats and the wider CPU image API stay in the backlog. |
| `LoadTextureFromImage` | Partial | R4 | `create_texture` uploads RGBA8 rows with optional padding. Other image formats need conversion. |
| `LoadTextureCubemap` | Missing | R6 | Upload six oriented faces from a strip or cross and support automatic layout detection. |
| `LoadRenderTexture` | Mapped | R4 | `create_render_target` returns a drawable texture. Sampling needs a completed target scope. |
| `LoadRenderTextureEx` | Partial | R4 | `create_render_target` fixes storage at RGBA8. The caller cannot select the format. |
| `IsTextureValid` | Missing | R4 | Query texture validity without drawing or releasing it. A nonzero ID can be stale. |
| `UnloadTexture` | Mapped | R4 | `release_texture` invalidates all handle copies and preserves work already queued. |
| `IsRenderTextureValid` | Missing | R4 | Query whether a handle still refers to a live render target. |
| `UnloadRenderTexture` | Mapped | R4 | `release_texture` releases a render target after `end_target`. It rejects an active target. |
| `UpdateTexture` | Missing | R4 | Replace every texel of an existing texture without changing its handle. |
| `UpdateTextureRec` | Missing | R4 | Replace only the texels inside the specified rectangle. |

## Texture sampling

The [mesh check](../../../verification/scenarios/mesh.md) uses UV (-1, 2), which clamps to the blue edge texel.
The [filtering checks](../../../verification/scenarios/filtering.md) cover nearest, linear and trilinear mesh draws on a single texture and sharp sprite atlas bounds, targets and text in the same frame, on both renderers.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GenTextureMipmaps` | Partial | R4 | `create_texture_with_mipmaps` builds and uploads a full static RGBA8 chain at texture creation. Existing textures cannot be regenerated in place. |
| `SetTextureFilter` | Partial | R4 | Textured mesh draws choose nearest, linear or trilinear per draw. Sprites and text use nearest. Anisotropic filtering is missing. |
| `SetTextureWrap` | Partial | R4 | `draw_mesh` clamps UVs to the outer texels. Repeat and mirror modes are missing. |

## Sprite drawing

The [atlas check](../../../verification/scenarios/sprites.md) rotates a 2 by 2 source region 90 degrees clockwise around (0.5, 1.5).
Its pivot lands at (100, 95). No magenta border texels appear.
[Jai sprites](../../../modules/mrknlib/README.md#drawing-sprites) clip at the viewport and require source regions to fit the texture.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawTexture` | Mapped | R4 | `draw_sprite` places the full texture at the given top-left position and applies tint. |
| `DrawTextureV` | Mapped | R4 | `draw_sprite` accepts a vector position in window units or target texels. |
| `DrawTextureEx` | Partial | R4 | `draw_sprite` needs degrees converted to radians and a positive scale on each axis. |
| `DrawTextureRec` | Partial | R4 | `draw_sprite` accepts integer source bounds. Fractional coordinates and flips via negative sizes need handling. |
| `DrawTexturePro` | Partial | R4 | `draw_sprite` needs the pivot in unscaled source texels, positive scales, and radians. Signed rectangles need separate handling. |
| `DrawTextureNPatch` | Missing | R4 | Resize three-patch and nine-patch regions while preserving the specified borders, pivot, and rotation. |

## Colors and pixel formats

A packing check converts RGBA (18, 52, 86, 120) to `0x12345678` and back.
A tightly packed 3 by 2 RGBA8 image needs 24 bytes. The Jai `Color` type stores four bytes.
The [color checks](../../../verification/scenarios/colors.md) and [pixel checks](../../../verification/scenarios/pixels.md) compare both with raylib.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ColorIsEqual` | Mapped | R4 | `a == b` compares all four channels. |
| `Fade` | Mapped | R4 | `with_alpha(color, alpha)` sets the opacity from 0 to 1. |
| `ColorToInt` | Mapped | R4 | `color_to_hex(color)` returns a `u32` with red in the highest byte. |
| `ColorNormalize` | Mapped | R4 | `color_to_vec4(color)` returns channels from 0 to 1. |
| `ColorFromNormalized` | Mapped | R4 | `color_from_vec4(channels)` clamps and rounds to the nearest byte. |
| `ColorToHSV` | Mapped | R4 | `color_to_hsv(color)` returns hue in degrees, saturation and value. |
| `ColorFromHSV` | Mapped | R4 | `color_from_hsv(hue, saturation, value)` takes degrees and wraps any hue. |
| `ColorTint` | Mapped | R4 | `tint_color(color, tint)` multiplies the channels. |
| `ColorBrightness` | Mapped | R4 | `adjust_brightness(color, amount)` takes -1 to 1. |
| `ColorContrast` | Mapped | R4 | `adjust_contrast(color, amount)` takes -1 to 1. |
| `ColorAlpha` | Mapped | R4 | `with_alpha(color, alpha)` sets the opacity from 0 to 1. |
| `ColorAlphaBlend` | Mapped | R4 | `blend_colors(tint_color(source, tint), destination)` blends by the source alpha. |
| `ColorLerp` | Mapped | R4 | `lerp(start, end, amount)` stops at both ends. |
| `GetColor` | Mapped | R4 | `color_from_hex(0x12345678)` reads red from the highest byte. |
| `GetPixelColor` | Mapped | R4 | `read_pixel(bytes, format)` returns the color and `ok`. `read_pixels` reads many. |
| `SetPixelColor` | Mapped | R4 | `write_pixel(bytes, format, color)` writes every uncompressed format. `write_pixels` writes many. |
| `GetPixelDataSize` | Mapped | R4 | `pixel_data_size(width, height, format)` counts whole blocks and reports a size above the limit. |
