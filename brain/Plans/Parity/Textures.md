# Images, textures, and colors

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#textures) · [Texture API](../../../modules/mrknlib/README.md#textures) · [Both renderers](../../../verification/scenarios/drawing.md)

[R2](../Release-2.md) plans PNG and JPEG file loading and per-draw mesh filtering.
R4 covers the wider image and texture API. Image text targets R5. Cubemaps target R6.
These checks describe expected results for parity review.

A CPU image owns editable pixels. A Jai `Texture` refers to GPU storage.
[Shapes](Shapes.md) and `draw_text` draw into a window or render target.
Neither edits a CPU image.

## CPU image input and output

A round-trip check saves a 3 by 2 PNG with different colors in each corner.
Both file and memory loads preserve dimensions, orientation, and alpha. Truncated input fails without a usable image.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadImage` | Missing | R4 | Decode a file into CPU pixels. `load_texture` returns a GPU handle. |
| `LoadImageRaw` | Missing | R4 | Skip a header and read pixels using the supplied size and format. |
| `LoadImageAnim` | Missing | R4 | Decode the ordered frames of an animated file and return the frame count. |
| `LoadImageAnimFromMemory` | Missing | R4 | Decode animation frames from encoded bytes and report their count. |
| `LoadImageFromMemory` | Missing | R4 | Decode a byte buffer using its file type. |
| `LoadImageFromTexture` | Missing | R4 | Read a GPU texture into a CPU image. Current fixtures rely on backend readback outside the public API. |
| `LoadImageFromScreen` | Missing | R4 | Capture the current screen pixels as a CPU image. |
| `IsImageValid` | Missing | R4 | Check the pixel storage, dimensions, format, and mip level count. |
| `UnloadImage` | Missing | R4 | Free the CPU storage for the image. |
| `ExportImage` | Missing | R4 | Encode an image to a file and report write failures. |
| `ExportImageToMemory` | Missing | R4 | Return encoded bytes and their length with a defined release operation. |
| `ExportImageAsCode` | Missing | R4 | Write source code containing the image bytes and metadata. |

## Image generation

A checkerboard check uses cells two pixels wide and one pixel high.
The first row begins with two pixels of the first color, then two of the second. The next row swaps colors.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GenImageColor` | Missing | R4 | Fill every pixel of a new image with one RGBA value. |
| `GenImageGradientLinear` | Missing | R4 | Blend two colors along a direction in degrees, with zero pointing vertically. |
| `GenImageGradientRadial` | Missing | R4 | Vary the blend by distance from the center and the requested density. |
| `GenImageGradientSquare` | Missing | R4 | Form square bands of color with an adjustable transition density. |
| `GenImageChecked` | Missing | R4 | Alternate two colors in cells of the specified width and height. |
| `GenImageWhiteNoise` | Missing | R4 | Distribute black and white pixels using the supplied noise factor. |
| `GenImagePerlinNoise` | Missing | R4 | Generate Perlin noise with a scale and separate horizontal and vertical offsets. |
| `GenImageCellular` | Missing | R4 | Generate a cellular pattern whose cell size depends on the tile size. |
| `GenImageText` | Missing | R5 | Map text data to grayscale pixels in an image of the requested dimensions. |

## Copies, formats, and alpha

A copy check trims a transparent border from a duplicate of a 3 by 3 image, leaving one opaque pixel.
The original still measures 3 by 3. Premultiplying RGBA (255, 0, 0, 85) gives (85, 0, 0, 85).

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageCopy` | Missing | R4 | Duplicate the image so edits and release leave the original intact. |
| `ImageFromImage` | Missing | R4 | Copy a rectangular region into a separate image. |
| `ImageFromChannel` | Missing | R4 | Extract a selected channel as a grayscale image. |
| `ImageText` | Missing | R5 | Rasterize text in the default font into a new image. |
| `ImageTextEx` | Missing | R5 | Rasterize a chosen font with size, spacing, and tint into a new image. |
| `ImageFormat` | Missing | R4 | Convert the stored pixels and update the format. |
| `ImageToPOT` | Missing | R4 | Pad each dimension to a power of two with the chosen fill color. |
| `ImageCrop` | Missing | R4 | Keep the selected rectangle and update the image dimensions. |
| `ImageAlphaCrop` | Missing | R4 | Trim the outer rows and columns that fail the alpha threshold. |
| `ImageAlphaClear` | Missing | R4 | Replace pixels that fail the alpha threshold with the supplied color. |
| `ImageAlphaMask` | Missing | R4 | Use another image as the source of opacity. |
| `ImageAlphaPremultiply` | Missing | R4 | Multiply RGB by alpha while preserving the alpha channel. |

## Filtering, resizing, and rotation

A rotation check starts with a 3 by 2 image. A clockwise quarter turn gives a 2 by 3 image
with the original top-left pixel at the top right. The reverse turn restores every byte.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageBlurGaussian` | Missing | R4 | Approximate a Gaussian blur with box filters at the chosen blur size. |
| `ImageKernelConvolution` | Missing | R4 | Filter pixels with a caller-supplied square kernel. |
| `ImageResize` | Missing | R4 | Resample the image to the requested dimensions with bicubic filtering. |
| `ImageResizeNN` | Missing | R4 | Resize by selecting the nearest source pixel for each output pixel. |
| `ImageResizeCanvas` | Missing | R4 | Move the image by an offset, clip excess pixels, and fill newly exposed space. |
| `ImageMipmaps` | Missing | R4 | Build the smaller image levels in CPU storage down to 1 by 1. |
| `ImageDither` | Missing | R4 | Diffuse quantization error with Floyd-Steinberg dithering at the requested channel depths. |
| `ImageFlipVertical` | Missing | R4 | Reverse the row order. |
| `ImageFlipHorizontal` | Missing | R4 | Reverse the pixel order within each row. |
| `ImageRotate` | Missing | R4 | Rotate by an angle in degrees and adjust the output bounds. |
| `ImageRotateCW` | Missing | R4 | Rotate the pixels a quarter turn clockwise. |
| `ImageRotateCCW` | Missing | R4 | Rotate the pixels a quarter turn counterclockwise. |

## Color edits and inspection

A palette check uses three opaque pixels in the order red, blue, red. With capacity four,
the palette holds two colors. The pixel array still holds three entries in the original order.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageColorTint` | Missing | R4 | Multiply each pixel by the tint and store the result. |
| `ImageColorInvert` | Missing | R4 | Invert the RGB channels without changing opacity. |
| `ImageColorGrayscale` | Missing | R4 | Reduce each color to a grayscale value. |
| `ImageColorContrast` | Missing | R4 | Adjust image contrast on a scale from -100 to 100. |
| `ImageColorBrightness` | Missing | R4 | Adjust brightness by a signed amount from -255 to 255. |
| `ImageColorReplace` | Missing | R4 | Replace only pixels that match the selected color. |
| `LoadImageColors` | Missing | R4 | Return an RGBA array with one entry per pixel in image order. |
| `LoadImagePalette` | Missing | R4 | Return distinct colors up to the supplied limit and report the count. |
| `UnloadImageColors` | Missing | R4 | Free the extracted pixel array independently of the image. |
| `UnloadImagePalette` | Missing | R4 | Free the palette independently of the source image. |
| `GetImageAlphaBorder` | Missing | R4 | Report the bounds of pixels above the alpha threshold without cropping. |
| `GetImageColor` | Missing | R4 | Read a single pixel at the given image coordinates as RGBA. |

## CPU pixels, lines, and triangles

A clipping check draws a horizontal line from (-2, 1) to (6, 1) on a 4 by 3 image.
All four pixels in the middle row change. Both neighboring rows keep their original bytes.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageClearBackground` | Missing | R4 | Overwrite the entire image with one background color. |
| `ImageDrawPixel` | Missing | R4 | Write one pixel at integer coordinates within the image. |
| `ImageDrawPixelV` | Missing | R4 | Convert a vector position to a pixel location before writing. |
| `ImageDrawLine` | Missing | R4 | Rasterize a thin segment between integer endpoints and clip at the image bounds. |
| `ImageDrawLineV` | Missing | R4 | Rasterize a thin segment with vector endpoints. |
| `ImageDrawLineEx` | Missing | R4 | Draw a segment with a specified width in pixels. |
| `ImageDrawLineStrip` | Missing | R4 | Connect adjacent points in order without closing the path. |
| `ImageDrawTriangle` | Missing | R4 | Fill the pixels inside a triangle with one color. |
| `ImageDrawTriangleGradient` | Missing | R4 | Interpolate the three vertex colors across the covered pixels. |
| `ImageDrawTriangleLines` | Missing | R4 | Draw the three edges and leave the interior untouched. |
| `ImageDrawTriangleFan` | Missing | R4 | Fill adjoining triangles with the first point as their common vertex. |
| `ImageDrawTriangleStrip` | Missing | R4 | Fill triangles formed by successive triples of points. |

## CPU rectangles and circles

A border check draws a 1-pixel outline around a 7 by 7 rectangle on a transparent image.
The border takes the stroke color and the center remains transparent.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageDrawRectangle` | Missing | R4 | Fill an integer rectangle clipped to the image. |
| `ImageDrawRectangleV` | Missing | R4 | Fill a rectangle given position and size vectors. |
| `ImageDrawRectangleRec` | Missing | R4 | Fill a rectangle given its bounds as one value. |
| `ImageDrawRectanglePro` | Missing | R4 | Rotate the filled rectangle around a local pivot before rasterizing it. |
| `ImageDrawRectangleLines` | Missing | R4 | Outline a rectangle at integer coordinates with a thin border. |
| `ImageDrawRectangleLinesEx` | Missing | R4 | Draw a border with the requested pixel thickness. |
| `ImageDrawRectangleGradientEx` | Missing | R4 | Blend four colors assigned to the corners in counterclockwise order. |
| `ImageDrawCircle` | Missing | R4 | Fill a disk with an integer center and radius. |
| `ImageDrawCircleV` | Missing | R4 | Fill a disk given its center as a vector. |
| `ImageDrawCircleLines` | Missing | R4 | Draw the perimeter at an integer center and radius. |
| `ImageDrawCircleLinesV` | Missing | R4 | Draw a thin circular outline around a vector center. |
| `ImageDrawCircleGradient` | Missing | R4 | Blend colors from the center of the disk to its edge. |

## CPU image and text composition

A check rotates a horizontal pair of opaque cells from a bordered atlas by a quarter turn.
The cells form a column in the destination. The border color stays out of the result.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ImageDrawImage` | Missing | R4 | Composite a tinted image at an integer destination position. |
| `ImageDrawImageEx` | Missing | R4 | Scale, rotate, and tint the full source image before composition. |
| `ImageDrawImageRec` | Missing | R4 | Copy a tinted source rectangle to a destination position with clipping. |
| `ImageDrawImagePro` | Missing | R4 | Fit the tinted source region to a destination rectangle and rotate it around a pivot. |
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
The [filtering checks](../../../verification/scenarios/filtering.md) cover nearest, linear and trilinear mesh draws on a single Vulkan texture and sharp sprite atlas bounds, targets and text in the same frame. Direct3D 12 smooth modes remain in [R2b](../Release-2b.md).

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GenTextureMipmaps` | Partial | R4 | `create_texture_with_mipmaps` builds and uploads a full static RGBA8 chain at Vulkan texture creation. Existing textures cannot be regenerated in place. |
| `SetTextureFilter` | Partial | R4 | Textured Vulkan mesh draws choose nearest, linear or trilinear per draw. Sprites and text use nearest. Direct3D 12 uses nearest for meshes. Anisotropic filtering is missing. |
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
Drawing with tint or alpha does not return a computed color to the caller.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ColorIsEqual` | Missing | R4 | Compare all four color channels, including alpha. |
| `Fade` | Missing | R4 | Return a color with opacity set by a fraction from 0 to 1. |
| `ColorToInt` | Missing | R4 | Pack RGBA into an integer with red in the highest byte. |
| `ColorNormalize` | Missing | R4 | Return four floating-point channels in the range 0 to 1. |
| `ColorFromNormalized` | Missing | R4 | Convert four normalized channels back to RGBA bytes. |
| `ColorToHSV` | Missing | R4 | Return hue in degrees and normalized saturation and value. |
| `ColorFromHSV` | Missing | R4 | Convert a hue angle, saturation, and value to an RGB color. |
| `ColorTint` | Missing | R4 | Multiply the channels of two colors and return the resulting color. |
| `ColorBrightness` | Missing | R4 | Adjust brightness by a factor from -1 to 1. |
| `ColorContrast` | Missing | R4 | Adjust contrast by a factor from -1 to 1. |
| `ColorAlpha` | Missing | R4 | Return the input RGB with alpha derived from a normalized value. |
| `ColorAlphaBlend` | Missing | R4 | Tint the source and blend it over the destination using alpha. |
| `ColorLerp` | Missing | R4 | Interpolate between two RGBA colors by a fraction. |
| `GetColor` | Missing | R4 | Unpack a hexadecimal RGBA value with alpha in the lowest byte. |
| `GetPixelColor` | Missing | R4 | Decode a pixel from the specified memory format into RGBA. |
| `SetPixelColor` | Missing | R4 | Encode an RGBA color at the destination in the selected format. |
| `GetPixelDataSize` | Missing | R4 | Compute the byte count for the given dimensions and pixel format, including compressed blocks. |
