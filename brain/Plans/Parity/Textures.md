# Images, textures, and colors

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#textures) · [Textures](../../../modules/mrknlib/textures.md) · [Images in memory](../../../modules/mrknlib/pixels.md) · [Colors](../../../modules/mrknlib/colors.md)

[What the columns mean](../Parity.md#coverage-rules). The guides list what a call does differently than in raylib.
Each table begins with results that the checks expect. Text on images comes with R5, cubemaps with R6.

An `Image` owns pixels in memory. A `Texture2D` is a picture on the graphics card. The calls that start with
`image_` change an `Image` and need no window. Calls on images give the same result on both renderers.

## CPU image input and output

Guide: [image files](../../../modules/mrknlib/image-files.md)

A round-trip check saves a 3 by 2 PNG with different colors in each corner.
Both file and memory loads preserve dimensions, orientation, and alpha. Truncated input fails without a usable image.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadImage` | `load_image(file_name)` | Both | R4 | The content decides about the format. PEP, KTX, ASTC, PKM and PVR [come with R8](Support.md#files-and-codecs). |
| `LoadImageRaw` | `load_image_raw(file_name, width, height, format, header_size = 0)` | Both | R4 | |
| `LoadImageAnim` | `load_image_anim(file_name, delays = null)` | Both | R4 | The second result is the number of frames. `delays` gets their times. |
| `LoadImageAnimFromMemory` | `load_image_anim_from_memory(file_type, file_data, delays = null)` | Both | R4 | The second result is the number of frames. `delays` gets their times. |
| `LoadImageFromMemory` | `load_image_from_memory(file_type, file_data)` | Both | R4 | |
| `LoadImageFromTexture` | `load_image_from_texture(texture)` | Both | R4 | Direct3D 12 cannot read a render texture in the frame that draws it. |
| `LoadImageFromScreen` | `load_image_from_screen()` | Vulkan | R4 | |
| `IsImageValid` | `is_image_valid(image)` | Both | R4 | The second result is the reason. |
| `UnloadImage` | `unload_image(image)` | Both | R4 | |
| `ExportImage` | `export_image(image, file_name)` | Both | R4 | |
| `ExportImageToMemory` | `export_image_to_memory(image, file_type)` | Both | R4 | Every format that `export_image` writes. raylib writes only PNG. |
| `ExportImageAsCode` | `export_image_as_code(image, file_name)` | Both | R4 | Writes Jai. raylib writes a C header. |

## Image generation

Guide: [new images](../../../modules/mrknlib/image-editing.md)

A checkerboard check uses cells two pixels wide and one pixel high.
The first row begins with two pixels of the first color, then two of the second. The next row swaps colors.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GenImageColor` | `gen_image_color(width, height, color)` | Both | R4 | |
| `GenImageGradientLinear` | `gen_image_gradient_linear(width, height, direction, start, end)` | Both | R4 | |
| `GenImageGradientRadial` | `gen_image_gradient_radial(width, height, density, inner, outer)` | Both | R4 | |
| `GenImageGradientSquare` | `gen_image_gradient_square(width, height, density, inner, outer)` | Both | R4 | |
| `GenImageChecked` | `gen_image_checked(width, height, checks_x, checks_y, col1, col2)` | Both | R4 | |
| `GenImageWhiteNoise` | `gen_image_white_noise(width, height, factor, next_value = get_random_value)` | Both | R4 | `next_value` can take the place of `get_random_value`. |
| `GenImagePerlinNoise` | `gen_image_perlin_noise(width, height, offset_x, offset_y, scale)` | Both | R4 | |
| `GenImageCellular` | `gen_image_cellular(width, height, tile_size, next_value = get_random_value)` | Both | R4 | `next_value` can take the place of `get_random_value`. |
| `GenImageText` | | Later | R5 | Map text data to grayscale pixels in an image of the requested dimensions. |

## Copies, formats, and alpha

Guide: [images in memory](../../../modules/mrknlib/pixels.md) · [editing](../../../modules/mrknlib/image-editing.md)

A copy check trims a transparent border from a duplicate of a 3 by 3 image, leaving one opaque pixel.
The original still measures 3 by 3. Premultiplying RGBA (255, 0, 0, 85) gives (85, 0, 0, 85).

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ImageCopy` | `image_copy(image)` | Both | R4 | |
| `ImageFromImage` | `image_from_image(image, rec)` | Both | R4 | |
| `ImageFromChannel` | `image_from_channel(image, selected_channel)` | Both | R4 | |
| `ImageText` | | Later | R5 | Rasterize text in the default font into a new image. |
| `ImageTextEx` | | Later | R5 | Rasterize a chosen font with size, spacing, and tint into a new image. |
| `ImageFormat` | `image_format(*image, new_format)` | Both | R4 | |
| `ImageToPOT` | `image_to_pot(*image, fill = BLANK)` | Both | R4 | |
| `ImageCrop` | `image_crop(*image, crop)` | Both | R4 | |
| `ImageAlphaCrop` | `image_alpha_crop(*image, threshold = 0)` | Both | R4 | |
| `ImageAlphaClear` | `image_alpha_clear(*image, color = BLANK, threshold = 0)` | Both | R4 | |
| `ImageAlphaMask` | `image_alpha_mask(*image, alpha_mask)` | Both | R4 | |
| `ImageAlphaPremultiply` | `image_alpha_premultiply(*image)` | Both | R4 | |

## Filtering, resizing, and rotation

Guide: [size and direction](../../../modules/mrknlib/image-editing.md#size-and-direction)

A rotation check starts with a 3 by 2 image. A clockwise quarter turn gives a 2 by 3 image
with the original top-left pixel at the top right. The reverse turn restores every byte.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ImageBlurGaussian` | `image_blur_gaussian(*image, blur_size)` | Both | R4 | |
| `ImageKernelConvolution` | `image_kernel_convolution(*image, kernel)` | Both | R4 | |
| `ImageResize` | `image_resize(*image, new_width, new_height)` | Both | R4 | |
| `ImageResizeNN` | `image_resize_nn(*image, new_width, new_height)` | Both | R4 | |
| `ImageResizeCanvas` | `image_resize_canvas(*image, new_width, new_height, offset_x = 0, offset_y = 0, fill = BLANK)` | Both | R4 | |
| `ImageMipmaps` | `image_mipmaps(*image)` | Both | R4 | |
| `ImageDither` | `image_dither(*image, r_bpp, g_bpp, b_bpp, a_bpp)` | Both | R4 | |
| `ImageFlipVertical` | `image_flip_vertical(*image)` | Both | R4 | |
| `ImageFlipHorizontal` | `image_flip_horizontal(*image)` | Both | R4 | |
| `ImageRotate` | `image_rotate(*image, degrees)` | Both | R4 | |
| `ImageRotateCW` | `image_rotate_cw(*image)` | Both | R4 | |
| `ImageRotateCCW` | `image_rotate_ccw(*image)` | Both | R4 | |

## Color edits and inspection

Guide: [colors and alpha](../../../modules/mrknlib/image-editing.md#colors-and-alpha) · [images in memory](../../../modules/mrknlib/pixels.md)

A palette check uses three opaque pixels in the order red, blue, red. With capacity four,
the palette holds two colors. The pixel array still holds three entries in the original order.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ImageColorTint` | `image_color_tint(*image, color)` | Both | R4 | |
| `ImageColorInvert` | `image_color_invert(*image)` | Both | R4 | |
| `ImageColorGrayscale` | `image_color_grayscale(*image)` | Both | R4 | |
| `ImageColorContrast` | `image_color_contrast(*image, contrast)` | Both | R4 | |
| `ImageColorBrightness` | `image_color_brightness(*image, brightness)` | Both | R4 | |
| `ImageColorReplace` | `image_color_replace(*image, color, replace)` | Both | R4 | |
| `LoadImageColors` | `load_image_colors(image)` | Both | R4 | |
| `LoadImagePalette` | `load_image_palette(image, max_palette_size)` | Both | R4 | The third result tells whether every color fits. |
| `UnloadImageColors` | `array_free(colors)` | Jai | R4 | From `Basic`. |
| `UnloadImagePalette` | `array_free(palette)` | Jai | R4 | From `Basic`. |
| `GetImageAlphaBorder` | `get_image_alpha_border(image, threshold = 0)` | Both | R4 | |
| `GetImageColor` | `get_image_color(image, x, y)` | Both | R4 | |

## CPU pixels, lines, and triangles

Guide: [drawing into an image](../../../modules/mrknlib/image-painting.md)

A clipping check draws a horizontal line from (-2, 1) to (6, 1) on a 4 by 3 image.
All four pixels in the middle row change. Both neighboring rows keep their original bytes.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ImageClearBackground` | `image_clear_background(*dst, color)` | Both | R4 | |
| `ImageDrawPixel` | `image_draw_pixel(*dst, x, y, color)` | Both | R4 | |
| `ImageDrawPixelV` | `image_draw_pixel(*dst, position, color)` | Both | R4 | |
| `ImageDrawLine` | `image_draw_line(*dst, start_x, start_y, end_x, end_y, color)` | Both | R4 | |
| `ImageDrawLineV` | `image_draw_line(*dst, start, end, color)` | Both | R4 | |
| `ImageDrawLineEx` | `image_draw_line(*dst, start, end, thick, color)` | Both | R4 | |
| `ImageDrawLineStrip` | `image_draw_line_strip(*dst, points, color)` | Both | R4 | |
| `ImageDrawTriangle` | `image_draw_triangle(*dst, v1, v2, v3, color)` | Both | R4 | |
| `ImageDrawTriangleGradient` | `image_draw_triangle_gradient(*dst, v1, v2, v3, c1, c2, c3)` | Both | R4 | |
| `ImageDrawTriangleLines` | `image_draw_triangle_lines(*dst, v1, v2, v3, color)` | Both | R4 | |
| `ImageDrawTriangleFan` | `image_draw_triangle_fan(*dst, points, color)` | Both | R4 | |
| `ImageDrawTriangleStrip` | `image_draw_triangle_strip(*dst, points, color)` | Both | R4 | |

## CPU rectangles and circles

Guide: [drawing into an image](../../../modules/mrknlib/image-painting.md)

A border check draws a 1-pixel outline around a 7 by 7 rectangle on a transparent image.
The border takes the stroke color and the center remains transparent.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ImageDrawRectangle` | `image_draw_rectangle(*dst, x, y, width, height, color)` | Both | R4 | |
| `ImageDrawRectangleV` | `image_draw_rectangle(*dst, position, size, color)` | Both | R4 | |
| `ImageDrawRectangleRec` | `image_draw_rectangle(*dst, rec, color)` | Both | R4 | |
| `ImageDrawRectanglePro` | `image_draw_rectangle(*dst, rec, origin, rotation, color)` | Both | R4 | |
| `ImageDrawRectangleLines` | `image_draw_rectangle_lines(*dst, x, y, width, height, color)` | Both | R4 | |
| `ImageDrawRectangleLinesEx` | `image_draw_rectangle_lines(*dst, rec, thick, color)` | Both | R4 | |
| `ImageDrawRectangleGradientEx` | `image_draw_rectangle_gradient(*dst, rec, top_left, bottom_left, bottom_right, top_right)` | Both | R4 | |
| `ImageDrawCircle` | `image_draw_circle(*dst, center_x, center_y, radius, color)` | Both | R4 | |
| `ImageDrawCircleV` | `image_draw_circle(*dst, center, radius, color)` | Both | R4 | |
| `ImageDrawCircleLines` | `image_draw_circle_lines(*dst, center_x, center_y, radius, color)` | Both | R4 | |
| `ImageDrawCircleLinesV` | `image_draw_circle_lines(*dst, center, radius, color)` | Both | R4 | |
| `ImageDrawCircleGradient` | `image_draw_circle_gradient(*dst, center, radius, inner, outer)` | Both | R4 | |

## CPU image and text composition

Guide: [one image into another](../../../modules/mrknlib/image-painting.md#draw-one-image-into-another)

A check rotates a horizontal pair of opaque cells from a bordered atlas by a quarter turn.
The cells form a column in the destination. The border color stays out of the result.
The [painting checks](../../../verification/scenarios/image-painting.md) cover these cases and compare every call with raylib.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ImageDrawImage` | `image_draw_image(*dst, src, x, y, tint = WHITE)` | Both | R4 | |
| `ImageDrawImageEx` | `image_draw_image(*dst, src, position, rotation, scale, tint = WHITE)` | Both | R4 | |
| `ImageDrawImageRec` | `image_draw_image(*dst, src, src_rec, position, tint = WHITE)` | Both | R4 | |
| `ImageDrawImagePro` | `image_draw_image(*dst, src, src_rec, dst_rec, origin, rotation, tint = WHITE)` | Both | R4 | Turns the image. raylib ignores `rotation`. |
| `ImageDrawText` | | Later | R5 | Write default-font glyphs into existing pixels at an integer position. |
| `ImageDrawTextEx` | | Later | R5 | Write glyphs from the selected font with a specified size, spacing, and tint. |
| `ImageDrawTextPro` | | Later | R5 | Rotate the text around a local origin when blending glyphs into the image. |

## GPU textures and render targets

Guide: [textures](../../../modules/mrknlib/textures.md) · [render textures](../../../modules/mrknlib/textures.md#render-textures)

The [upload checks](../../../verification/scenarios/textures.md) compare all 24 bytes of a 3 by 2 RGBA texture after the caller overwrites its input.
The [target checks](../../../verification/scenarios/targets.md) cover release before presentation. Queued draws keep their pixels while new draws reject the stale handle.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadTexture` | `load_texture(file_name)` | Both | R4 | PNG, JPEG and BMP files. For the others use `load_image` and `load_texture_from_image`. |
| `LoadTextureFromImage` | `load_texture_from_image(image)` | Both | R4 | |
| `LoadTextureCubemap` | | Later | R6 | `load_texture_cubemap` returns an error for now. Upload six oriented faces from a strip or cross and support automatic layout detection. |
| `LoadRenderTexture` | `load_render_texture(width, height)` | Both | R4 | |
| `LoadRenderTextureEx` | `load_render_texture(width, height, format)` | Both | R4 | `UNCOMPRESSED_R8G8B8A8` on both. `UNCOMPRESSED_R16G16B16A16` needs Vulkan (#110). Other formats are refused. |
| `IsTextureValid` | `is_texture_valid(texture)` | Both | R4 | |
| `UnloadTexture` | `unload_texture(texture)` | Both | R4 | |
| `IsRenderTextureValid` | `is_render_texture_valid(target)` | Both | R4 | |
| `UnloadRenderTexture` | `unload_render_texture(target)` | Both | R4 | |
| `UpdateTexture` | `update_texture(texture, pixels)` | Vulkan | R4 | |
| `UpdateTextureRec` | `update_texture(texture, rec, pixels)` | Vulkan | R4 | |

## Texture sampling

Guide: [filter](../../../modules/mrknlib/textures.md#filter) · [wrap](../../../modules/mrknlib/textures.md#wrap) · [smaller levels](../../../modules/mrknlib/textures.md#smaller-levels)

The [mesh check](../../../verification/scenarios/mesh.md) uses UV (-1, 2) with the wrap mode `.CLAMP`, which shows the blue edge texel.
The [filtering checks](../../../verification/scenarios/filtering.md) cover nearest, linear and trilinear mesh draws on a single texture and sharp sprite atlas bounds, targets and text in the same frame, on both renderers.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GenTextureMipmaps` | `gen_texture_mipmaps(*texture)` | Vulkan | R4 | |
| `SetTextureFilter` | `set_texture_filter(texture, filter)` | Vulkan | R4 | On Direct3D 12 for meshes only, without the anisotropic filters. |
| `SetTextureWrap` | `set_texture_wrap(texture, wrap)` | Vulkan | R4 | On Direct3D 12 for meshes only, `.REPEAT` and `.CLAMP`. |

## Sprite drawing

Guide: [draw a texture](../../../modules/mrknlib/textures.md#draw-a-texture)

The [atlas check](../../../verification/scenarios/sprites.md) rotates a 2 by 2 source region 90 degrees clockwise around (0.5, 1.5).
Its pivot lands at (100, 95). No magenta border texels appear.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawTexture` | `draw_texture(texture, x, y, tint = WHITE)` | Both | R4 | |
| `DrawTextureV` | `draw_texture(texture, position, tint = WHITE)` | Both | R4 | |
| `DrawTextureEx` | `draw_texture(texture, position, rotation, scale, tint = WHITE)` | Both | R4 | |
| `DrawTextureRec` | `draw_texture(texture, source, position, tint = WHITE)` | Both | R4 | A source that leaves the texture follows the wrap mode. That needs Vulkan (#110). |
| `DrawTexturePro` | `draw_texture(texture, source, dest, origin, rotation, tint = WHITE)` | Both | R4 | A source that leaves the texture follows the wrap mode. That needs Vulkan (#110). |
| `DrawTextureNPatch` | `draw_texture_npatch(texture, info, dest, origin, rotation, tint = WHITE)` | Both | R4 | |

## Colors and pixel formats

Guide: [colors](../../../modules/mrknlib/colors.md) · [pixels](../../../modules/mrknlib/pixels.md)

A packing check converts RGBA (18, 52, 86, 120) to `0x12345678` and back.
A tightly packed 3 by 2 RGBA8 image needs 24 bytes. The Jai `Color` type stores four bytes.
The [color checks](../../../verification/scenarios/colors.md) and [pixel checks](../../../verification/scenarios/pixels.md) compare both with raylib.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ColorIsEqual` | `color_is_equal(a, b)` | Both | R4 | `a == b` does the same. |
| `Fade` | `fade(color, alpha)` | Both | R4 | The same call as `color_alpha`. |
| `ColorToInt` | `color_to_int(color)` | Both | R4 | |
| `ColorNormalize` | `color_normalize(color)` | Both | R4 | |
| `ColorFromNormalized` | `color_from_normalized(channels)` | Both | R4 | |
| `ColorToHSV` | `color_to_hsv(color)` | Both | R4 | |
| `ColorFromHSV` | `color_from_hsv(hue, saturation, value)` | Both | R4 | |
| `ColorTint` | `color_tint(color, tint)` | Both | R4 | |
| `ColorBrightness` | `color_brightness(color, amount)` | Both | R4 | |
| `ColorContrast` | `color_contrast(color, amount)` | Both | R4 | |
| `ColorAlpha` | `color_alpha(color, alpha)` | Both | R4 | |
| `ColorAlphaBlend` | `color_alpha_blend(dst, src, tint = WHITE)` | Both | R4 | |
| `ColorLerp` | `color_lerp(start, end, amount)` | Both | R4 | |
| `GetColor` | `get_color(rgba)` | Both | R4 | |
| `GetPixelColor` | `get_pixel_color(bytes, format)` | Both | R4 | |
| `SetPixelColor` | `set_pixel_color(bytes, color, format)` | Both | R4 | |
| `GetPixelDataSize` | `get_pixel_data_size(width, height, format, mipmaps = 1)` | Both | R4 | The second result is the reason if the size is too large. |
