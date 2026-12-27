# Verify drawing into images on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [drawing fixture](../fixtures/image_paint.jai) and the
[comparison with raylib](../fixtures/image_paint_raylib.jai) from the project
root in PowerShell. The second one imports the raylib 6.2 library bundled with
Jacket. Neither needs a window.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    foreach ($name in 'image_paint', 'image_paint_raylib') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & ".\build\$name.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
```

Expect one line per group of checks, then `PASS image_paint` and
`PASS image_paint_raylib`. Each program exits with code `0` on success. The
first mismatch prints `FAIL` with the values and exits with code `1`. The two
programs take about 10 and 25 seconds, with the build.

The [guide](../../modules/mrknlib/image-painting.md) defines each call.

## Check small pictures

The fixture holds each picture as rows of letters, worked out by hand. These
are some of them. `.` is an unpainted pixel.

| Shape | Image | Expected rows |
| --- | --- | --- |
| Line from (1, 1) to (7, 4), in both directions | 9 by 6 | `.........` `.R.......` `..RR.....` `....RR...` `......RR.` `.........` |
| Line from (-2, 1) to (6, 1) | 4 by 3 | `....` `RRRR` `....` |
| Line from (2, 0) to (3, 4), 3 wide | 6 by 5 | `.RRR..` `.RRR..` `..RRR.` `..RRR.` `..RRR.` |
| Triangle (1, 1), (7, 1), (1, 4), in all six corner orders | 9 by 6 | `.........` `.RRRRRRR.` `.RRRRR...` `.RRR.....` `.R.......` `.........` |
| Triangle outline (0, 0), (4, 0), (0, 4) | 5 by 5 | `RRRRR` `R..R.` `R.R..` `RR...` `R....` |
| Border 2 wide around (1, 1, 6, 5) | 8 by 7 | `........` `.RRRRRR.` `.RRRRRR.` `.RR..RR.` `.RRRRRR.` `.RRRRRR.` `........` |
| Rectangle (2, 2, 4, 4) turned by an eighth around its middle | 8 by 8 | `........` `........` `...RR...` `..RRRR..` `..RRRR..` `...RR...` `........` `........` |
| Circle at (4, 4) with radius 3 | 9 by 9 | `.........` `...RRR...` `..RRRRR..` `.RRRRRRR.` `.RRRRRRR.` `.RRRRRRR.` `..RRRRR..` `...RRR...` `.........` |

For the turned rectangle, a pixel is inside when its distance across plus its
distance down from the middle is below 2.83. For the triangle, the sloped edge
moves 2 pixels to the left in each row.

The other pictures cover these cases.

- Shapes past each edge and corner, and shapes that contain the whole image
- Rectangles without a size, thickness of 0 and less, a radius of 0 and less
- Lines and triangles whose points are the same or lie on one line
- Edges that pass through pixel centers, also after a quarter turn
- Lines, circles, triangles and rectangles with coordinates of a billion

## Check shared edges

Two triangles split a rectangle from (0, 0) to (23, 16). Every pixel must be
painted. The only pixels painted by both are the ones exactly on the shared
edge, where 23 y = 16 x. raylib paints them twice too.

Eight triangles around a random point, with fractions in the corners, must
cover the same rectangle without a gap. The fixture repeats this 2000 times.

## Check gradients

The corners use (200, 0, 0), (0, 200, 0) and (0, 0, 200).

| Shape | Pixel | Expected |
| --- | --- | --- |
| Rectangle of 2 by 2, fourth corner (200, 200, 0) | (0, 0), (1, 0) | (200, 0, 0), (200, 100, 0) |
| The same | (0, 1), (1, 1) | (100, 100, 0), (100, 100, 50) |
| Triangle (0, 0), (4, 0), (0, 4) | The corners | (200, 0, 0), (0, 200, 0), (0, 0, 200) |
| The same | (2, 0), (1, 1) | (100, 100, 0), (100, 50, 50) |
| Triangle (0, 0), (3, 0), (0, 3) | (1, 1), its center | (67, 67, 67) |
| Circle at (2.5, 0.5), radius 2.5, (200, 0, 40) to (0, 200, 40) | (2, 0), its center | (200, 0, 40) |
| The same | (3, 0), (4, 0), (4, 1) | (120, 80, 40), (40, 160, 40), (21, 179, 40) |

Four different corner colors show their order. The pixel at (4, 1) of the
circle is √5 = 2.236 from the center, so 0.894 of the way to the outer color.

## Check images

The source is 2 wide and 3 high with six colors, `RG`, `BW`, `YK`.

| Call | Expected rows |
| --- | --- |
| Quarter turn at (3, 0) | `YBR` `KWG` `...` |
| Half turn at (2, 3) | `KY.` `WB.` `GR.` |
| Quarter turn back at (0, 2) | `GWK` `RBY` `...` |
| Scale 2 | `RRGG.` `RRGG.` `BBWW.` `BBWW.` `YYKK.` `YYKK.` |
| `RGBW` over `WBGR` with scale 0.5 | `BR.` `...` |
| Region (-1, 0, 2, 1) of the same source into 2 by 1 | `RR` |
| The same source into (-1.75, -0.5, 4.5, 2.5) | `GBW..` `BGR..` |
| (0, 0, 2, 2) of the first source into (2, 2, 4, 2), 90 degrees around (2, 1) | `......` `...BR.` `...BR.` `...WG.` `...WG.` `......` |

A region drawn at another size without a rotation must equal the same region after
`image_resize`, byte for byte. Five cases enlarge, shrink, reach past the image and past
the source. Two pixels, red and blue, stretched to a width of 2 billion must be
(115, 81, 148, 255), their average, in the middle.

An atlas check copies two cells from inside a border and turns them by a
quarter. No border color may appear.

| Source | Below | Expected |
| --- | --- | --- |
| (255, 0, 0, 128) | (0, 0, 255, 255) | (128, 0, 127, 255) |
| (255, 0, 0, 128) | (0, 255, 0, 128) | (170, 85, 0, 192) |
| (255, 0, 0, 128) | (9, 9, 9, 0) | (255, 0, 0, 128) |
| (200, 100, 50, 255) with tint (128, 255, 0, 255) | Black | (100, 100, 0, 255) |
| (200, 100, 50, 255) with tint alpha 128 | Black | (100, 50, 25, 255) |
| (255, 255, 255, 128) | Black in `UNCOMPRESSED_R5G6B5` | `0x8410` |
| (4, 0.25, -1, 1) as floats | (∞, 0, 0, 1) in `UNCOMPRESSED_R32G32B32A32` | (4, 0.25, -1, 1) |
| (4, 0, 0, 0.5) as floats | (0, 2, 0, 1) in the same format | (2, 1, 0, 1) |
| (7, 7, 7, 0) and (7, 7, 7, NaN) as floats | (0.1, 0.2, 0.3, 0.4) in the same format | (0.1, 0.2, 0.3, 0.4) |

A sweep of all 256 source opacities over 256 pixels with opacities 0 to 255
must stay within half a step of the exact fraction. A shape with alpha 128
must be stored as it is.

## Check ownership, overlap and refusals

- An image painted on itself, with and without scale and angle, must equal
  the result from a copy. So must two borrowed images that share rows.
- The allocation count must return to zero. If the allocator returns null,
  the call must fail and change nothing.
- Painting an image with four levels must leave one valid level. Painting a
  borrowed level must reach its parent, which keeps its four levels.
- Each number with a fraction in each call is replaced by NaN, ∞ and -∞, 267 calls in all. Every
  call must return an error and leave the image struct and its bytes unchanged.
- An empty image, a wrong size, an unknown format, a compressed image, a bad
  source and a negative region or destination must do the same.
- 98800 random calls in all formats, with the image as its own source, use
  numbers up to 3.4e38. 64 bytes on each side of the pixels must not change.

## Compare with raylib

Image sizes vary from 1 by 1 to 40 by 40. Coordinates run past every edge.

| raylib call | Compared | Differences |
| --- | --- | --- |
| `ImageDrawPixel`, `ImageDrawPixelV`, `ImageClearBackground` | 20000 images, 13 formats | None |
| `ImageDrawLine`, `ImageDrawLineV`, `ImageDrawLineEx`, `ImageDrawLineStrip` | 65000 images | None. Of 10000 lines with negative fractions, 2299 differ from `ImageDrawLineV`. They match `ImageDrawLine` between the nearest pixels. |
| `ImageDrawTriangle`, `ImageDrawTriangleLines`, `ImageDrawTriangleFan`, `ImageDrawTriangleStrip` | 50000 images, whole corners to fill | None |
| `ImageDrawTriangle` with fractions | 5000 images, 902723 pixels inside | raylib misplaces 39669. The fixture tests each pixel against the three edges. |
| `ImageDrawTriangleGradient` | 1208036 channels | 1132115 are 1 to 3 higher |
| `ImageDrawRectangle`, `ImageDrawRectangleRec`, `ImageDrawRectangleLines`, `ImageDrawRectangleLinesEx` | About 45000 images | None. raylib cuts 773 of 5000 rectangles with fractions short. They match when raylib gets a larger image. |
| `ImageDrawRectanglePro` | 10000 images, 209308 pixels | None |
| `ImageDrawRectangleGradientEx` | 8477984 channels | 623595 are 1 higher |
| `ImageDrawCircle`, `ImageDrawCircleV`, `ImageDrawCircleLines`, `ImageDrawCircleLinesV` | Each radius from 0 to 300, 20000 random circles | None |
| `ImageDrawCircleGradient` | 8385612 channels | 1402018 are 1 higher. 9 pixels with a center on the edge are left out. |
| Four shapes in each format | 5200 images | The same pixels. 28445 gray values are 1 higher. |
| `ImageDrawImage`, `ImageDrawImageRec`, `ImageDrawImagePro`, opaque | 50000 images | None. At negative fractions raylib gets the position without its fraction, because it cuts a column or row more. |
| `ImageDrawImage` with alpha and tint over opaque pixels | 8514756 channels | 234278 differ by at most 2 |
| `ImageDrawImageEx` | 10000 images, 412326 pixels | None |
| `ImageDrawImagePro`, clipped and scaled in one color | 5000 images | None |
| `ImageDrawImagePro`, scaled region that may reach past the source | 2000 images, 3413016 channels | 71 differ by 1. raylib gets the destination without its fractions. |
| `ImageDrawImage` between formats | 13 sources, 7 targets | 8-bit channels -1 to 2, packed channels one step |

raylib drops the fraction where this library rounds, so its values are lower.
It does so several times when it turns a half float into gray. Other random
colors can give 3 there, and the fixture allows it. Blending divides by 256
instead of 255, which gives the 2.

The fixture gives `ImageDrawLineEx` negative whole coordinates as n - 0.6,
because raylib moves n itself to n + 1.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the programs exit,
remove only the files this run created in `build/`.
