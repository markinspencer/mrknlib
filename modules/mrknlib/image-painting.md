# Paint into images in memory

These calls draw into the pixels of an [`Image`](pixels.md). They need no
window. Their names start with `paint_`, so they cannot be confused with
`draw_line` and the other calls that draw on the graphics card.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := create_image(64, 48, SKYBLUE);
    if error { print("%\n", error); return; }
    defer release_image(*image);
    stamp := create_image(8, 8, .{255, 0, 0, 128});
    defer release_image(*stamp);

    paint_rectangle(*image, .{0, 32, 64, 16}, DARKGREEN);
    paint_circle(*image, .{50, 10}, 6, YELLOW);
    paint_line(*image, .{0, 31}, .{63, 20}, BROWN, thickness = 3);
    paint_image(*image, stamp, .{4, 4});

    print("% %\n", read_pixel(image, 50, 10), read_pixel(image, 4, 4));
}
```

This prints `{253, 249, 0, 255} {179, 95, 127, 255}`.

| raylib | Jai |
| --- | --- |
| `ImageClearBackground` | `clear_image(*image, color);` |
| `ImageDrawPixel` | `paint_pixel(*image, x, y, color);` |
| `ImageDrawPixelV` | `paint_pixel(*image, position, color);` |
| `ImageDrawLine`, `ImageDrawLineV` | `paint_line(*image, start, end, color);` |
| `ImageDrawLineEx` | `paint_line(*image, start, end, color, thickness = 3);` |
| `ImageDrawLineStrip` | `paint_line_strip(*image, points, color);` |
| `ImageDrawTriangle` | `paint_triangle(*image, a, b, c, color);` |
| `ImageDrawTriangleGradient` | `paint_triangle(*image, a, b, c, a_color, b_color, c_color);` |
| `ImageDrawTriangleLines` | `paint_triangle_lines(*image, a, b, c, color);` |
| `ImageDrawTriangleFan` | `paint_triangle_fan(*image, points, color);` |
| `ImageDrawTriangleStrip` | `paint_triangle_strip(*image, points, color);` |
| `ImageDrawRectangle`, `ImageDrawRectangleRec` | `paint_rectangle(*image, .{x, y, width, height}, color);` |
| `ImageDrawRectangleV` | `paint_rectangle(*image, .{position.x, position.y, size.x, size.y}, color);` |
| `ImageDrawRectanglePro` | `paint_rectangle(*image, rectangle, color, radians, origin);` |
| `ImageDrawRectangleLines` | `paint_rectangle_lines(*image, rectangle, color);` |
| `ImageDrawRectangleLinesEx` | `paint_rectangle_lines(*image, rectangle, color, thickness = 2);` |
| `ImageDrawRectangleGradientEx` | `paint_rectangle(*image, rectangle, top_left, bottom_left, bottom_right, top_right);` |
| `ImageDrawCircle`, `ImageDrawCircleV` | `paint_circle(*image, center, radius, color);` |
| `ImageDrawCircleLines`, `ImageDrawCircleLinesV` | `paint_circle_lines(*image, center, radius, color);` |
| `ImageDrawCircleGradient` | `paint_circle(*image, center, radius, inner, outer);` |
| `ImageDrawImage` | `paint_image(*image, source, .{x, y}, tint);` |
| `ImageDrawImageEx` | `paint_image(*image, source, position, tint, scale, radians);` |
| `ImageDrawImageRec` | `paint_image(*image, source, region, .{x, y, region.width, region.height}, tint);` |
| `ImageDrawImagePro` | `paint_image(*image, source, region, destination, tint, radians, origin);` |

## Results and errors

Every call returns `bool, error: string`. The pixels outside the image are
left out, and the call still returns `true`. An empty shape, such as a
rectangle without a width or a line without a thickness, paints nothing and
returns `true`.

A call returns `false` and an error, and changes nothing, in these cases.

- The image or the source is invalid or compressed.
- A position, size, angle or scale is NaN or infinite.
- The region or destination of `paint_image` has a negative width or height.
- `paint_image` needs a copy of an overlapping source and gets no memory.

The time a shape takes depends on the image, not on the size of the shape. A
line or a circle with coordinates of a billion takes no longer than one that
fills the image.

## Formats, borrowed images and mip levels

All 13 uncompressed formats work as the image and as the source. The image
keeps its size, format and pixel memory, so painting also works on an image
that borrows its pixels.

A successful call leaves the image with one mip level, even when the shape is
empty or outside. The smaller levels would no longer match. Their memory
stays in use until `release_image`. Build the levels after you finish
painting. To paint a smaller level itself, pass the borrowed image from
`image_level`. Its parent keeps all its levels.

## Colors

A shape replaces pixels. A half transparent color is stored with its alpha
and does not mix with the color below.

An image is blended with straight alpha, by the same rule as `color_alpha_blend`.
Each source color is multiplied by the tint first. Calculations use float
values, so a pixel is rounded once, when it is stored. A float format keeps
values above 1. Alpha outside 0 to 1 counts as the nearest end, and a NaN alpha
as 0.

Gradients blend all four channels, also without rounding between steps.

## Which pixels a shape covers

x runs to the right and y runs down. Angles are in radians and turn clockwise
on screen.

- **Pixels** drop the fraction of a position.
- **Lines** round both ends to the nearest pixel and paint both of them. A
  thickness adds pixels below and above a line that is wider than it is tall,
  and to the right and left of any other line. An even thickness has its extra
  pixel below or to the right. A line whose ends are the same pixel
  paints `thickness` pixels side by side.
- **Triangles** cover every pixel whose whole-number position is inside or on
  an edge. The order of the corners does not matter. Triangles that share an
  edge both paint the pixels exactly on it, and leave no gap.
- **Triangle outlines** drop the fractions of the corners.
- **Rectangles** drop the fractions of the position and the size. When the
  position is negative, the part before 0 is cut off first and then the
  fraction is dropped.
- **Borders** lie inside the rectangle. A border too thick for the rectangle
  fills it.
- **Turned rectangles** cover the pixels whose centers are inside. A center on
  the left or top edge is inside, and on the right or bottom edge outside.
- **Circles** drop the fractions of the center and the radius. A radius from 0
  to below 1 is one pixel. A negative radius paints nothing.

Gradients cover the pixels below.

- **Rectangle gradients** cover every pixel the rectangle touches. A pixel
  takes the color at its left and top edge, so only the top left pixel has
  exactly the color of its corner.
- **Triangle gradients** cover the same pixels as a triangle. A pixel at a
  corner has exactly the color of that corner.
- **Circle gradients** cover the pixels whose centers are inside, and keep the
  fractions of the center and the radius.

`paint_rectangle` with an angle turns the rectangle around `origin`, measured
from its top left corner. An angle of 0 leaves it in place. To place the pivot
at a point instead, subtract the origin from the position. The call with an
angle keeps fractions. Leave the angle out for the rule that drops them.

## Images

`paint_image` with a position keeps fractions. It turns and scales around the
top left corner of the source. A negative scale turns the source by half a
turn.

`paint_image` with a region copies part of the source into a destination
rectangle and drops the fractions of both. The part of the region outside the
source is cut off first, and the rest fills the whole destination. A region
from x = -0.5 with a width of 2 takes one column. The destination keeps its
size at a negative position, unlike a solid rectangle. It turns around
`origin` in the same way as a rectangle.

Each pixel takes the nearest source pixel to its center. Scaled images have
sharp edges, and scaling down skips pixels. For a smooth result, copy the
region and [resize it](image-editing.md#change-the-shape) first:

```jai
paint_smoothed :: (image: *Image, source: Image, region: Rectangle, destination: Rectangle) -> bool, string {
    inside := rectangle_intersection(region, .{0, 0, xx source.width, xx source.height});
    piece, error := image_region(source, inside);
    if error return false, error;
    defer release_image(*piece);
    resized, resize_error := resize_image(*piece, cast(s32) destination.width, cast(s32) destination.height);
    if !resized return false, resize_error;
    painted, paint_error := paint_image(image, piece, .{0, 0, xx piece.width, xx piece.height}, destination);
    return painted, paint_error;
}
```

The source may be the image itself, one of its levels, or another image that
shares its memory. The result is the same as painting from a copy. When the
first levels overlap, the call copies the region with `context.allocator` and
frees the copy before it returns.

## Differences from raylib

- raylib drops fractions of 8-bit channels. Gradients of rectangles and
  circles are the same or 1 higher here, triangle gradients up to 3 higher.
  Its center of a triangle can have an alpha of 253 between opaque corners.
- `ImageDrawLineV` and `ImageDrawLineEx` move a negative whole coordinate by
  one pixel. A line from (-1, 0) to (-1, 3) appears in column 0. Here it stays
  outside, as with `ImageDrawLine`.
- `ImageDrawLine` leaves its path when a line is longer than 32767 pixels.
  From (0, 0) to (40000, 35000) it paints only the first pixel in a 6 by 4
  image.
- `ImageDrawLineEx` paints nothing for a line of one point, and a line one
  pixel wide for a thickness of 0.
- `ImageDrawTriangle` drops the fractions of edge lengths. Four triangles
  around (3.7, 5.3) in a square of 8 leave a hole, and other pixels land
  outside their triangle.
- `ImageDrawRectangleRec` cuts a rectangle with a fraction short when it
  reaches past the right or bottom. (0.5, 0.5, 9, 9) misses the last column
  and row of a 6 by 4 image. The same happens to an image at such a position,
  and to an image at a negative fraction. At x = -0.5 it loses its last column.
- `ImageDrawRectangleV` drops the fractions of a negative position before it
  cuts the rectangle. From x = -1.5 with a width of 5 it paints 4 columns. Here
  it is 3, as with `ImageDrawRectangleRec`.
- With fractions, `ImageDrawRectangleLinesEx` can paint the right border one
  column outside the top one. Here the border is closed.
- An empty rectangle paints one pixel in raylib.
- A border of raylib leaves the rectangle when it is too thick. With a
  thickness of 5 on a 3 by 3 rectangle it covers 8 rows.
- `ImageDrawImagePro` ignores the angle and the origin. Here they work as in
  `ImageDrawRectanglePro`.
- `ImageDrawImagePro` smooths a scaled image, as `paint_smoothed` [does
  above](#images). `ImageDrawImageEx` takes the nearest pixel, and so do both
  forms of `paint_image`.
- `ImageDrawImagePro` crashes for a region with a negative width.
- `ImageDrawImagePro`, `ImageDrawImageRec` and `ImageDrawImage` ignore the color
  of an opaque tint if the source format has no alpha. They paint into a float
  format only from the same format without alpha.
- `ColorAlphaBlend` in raylib divides by 256 instead of 255 and wraps for
  faint colors. Over opaque pixels its result is within 2 of the one here.
- raylib paints solid shapes into the first mip level only. An image reaches
  the smaller levels only if both images have some.

[Image guide](pixels.md) · [Editing guide](image-editing.md) · [Color guide](colors.md) · [Painting scenario](../../verification/scenarios/image-painting.md)
