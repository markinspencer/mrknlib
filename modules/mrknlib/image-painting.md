# Draw into images

These calls draw into the pixels of an [`Image`](pixels.md) in memory. They need
no window. Their names start with `image_draw_` and the first argument is the
address of the image. Everything else is as in the calls that draw to the window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := gen_image_color(64, 48, SKYBLUE);
    if error { print("%\n", error); return; }
    defer unload_image(image);
    stamp := gen_image_color(8, 8, .{255, 0, 0, 128});
    defer unload_image(stamp);

    image_draw_rectangle(*image, 0, 32, 64, 16, DARKGREEN);
    image_draw_circle(*image, 50, 10, 6, YELLOW);
    image_draw_line(*image, .{0, 31}, .{63, 20}, 3, BROWN);
    image_draw_image(*image, stamp, 4, 4);

    print("% %\n", get_image_color(image, 50, 10), get_image_color(image, 4, 4));
}
```

This prints `{253, 249, 0, 255} {179, 95, 127, 255}`.

| raylib | Jai |
| --- | --- |
| `ImageClearBackground` | `image_clear_background(*image, color);` |
| `ImageDrawPixel` | `image_draw_pixel(*image, x, y, color);` |
| `ImageDrawPixelV` | `image_draw_pixel(*image, position, color);` |
| `ImageDrawLine` | `image_draw_line(*image, start_x, start_y, end_x, end_y, color);` |
| `ImageDrawLineV` | `image_draw_line(*image, start, end, color);` |
| `ImageDrawLineEx` | `image_draw_line(*image, start, end, thick, color);` |
| `ImageDrawLineStrip` | `image_draw_line_strip(*image, points, color);` |
| `ImageDrawCircle` | `image_draw_circle(*image, center_x, center_y, radius, color);` |
| `ImageDrawCircleV` | `image_draw_circle(*image, center, radius, color);` |
| `ImageDrawCircleLines` | `image_draw_circle_lines(*image, center_x, center_y, radius, color);` |
| `ImageDrawCircleLinesV` | `image_draw_circle_lines(*image, center, radius, color);` |
| `ImageDrawCircleGradient` | `image_draw_circle_gradient(*image, center, radius, inner, outer);` |
| `ImageDrawRectangle` | `image_draw_rectangle(*image, x, y, width, height, color);` |
| `ImageDrawRectangleV` | `image_draw_rectangle(*image, position, size, color);` |
| `ImageDrawRectangleRec` | `image_draw_rectangle(*image, rec, color);` |
| `ImageDrawRectanglePro` | `image_draw_rectangle(*image, rec, origin, rotation, color);` |
| `ImageDrawRectangleLines` | `image_draw_rectangle_lines(*image, x, y, width, height, color);` |
| `ImageDrawRectangleLinesEx` | `image_draw_rectangle_lines(*image, rec, thick, color);` |
| `ImageDrawRectangleGradientEx` | `image_draw_rectangle_gradient(*image, rec, top_left, bottom_left, bottom_right, top_right);` |
| `ImageDrawTriangle` | `image_draw_triangle(*image, v1, v2, v3, color);` |
| `ImageDrawTriangleGradient` | `image_draw_triangle_gradient(*image, v1, v2, v3, c1, c2, c3);` |
| `ImageDrawTriangleLines` | `image_draw_triangle_lines(*image, v1, v2, v3, color);` |
| `ImageDrawTriangleFan` | `image_draw_triangle_fan(*image, points, color);` |
| `ImageDrawTriangleStrip` | `image_draw_triangle_strip(*image, points, color);` |
| `ImageDrawImage` | `image_draw_image(*image, src, x, y, tint);` |
| `ImageDrawImageEx` | `image_draw_image(*image, src, position, rotation, scale, tint);` |
| `ImageDrawImageRec` | `image_draw_image(*image, src, src_rec, position, tint);` |
| `ImageDrawImagePro` | `image_draw_image(*image, src, src_rec, dst_rec, origin, rotation, tint);` |
| `ImageDrawText` | `image_draw_text(*image, text, x, y, font_size, color);` |
| `ImageDrawTextEx` | `image_draw_text(*image, font, text, position, font_size, spacing, tint);` |
| `ImageDrawTextPro` | `image_draw_text(*image, font, text, position, origin, rotation, font_size, spacing, tint);` |

`tint` is `WHITE` if you leave it out. Angles are in degrees, clockwise.

Every call returns `ok, error`. Parts outside the image are left out, and an
empty shape draws nothing. Neither is an error. An empty or compressed image and
a number that is not finite are errors, and then nothing changes.

## Colors

A shape replaces the pixels below it, with its alpha. A half transparent
rectangle makes the image half transparent there.

An image and a text are blended over what is there, after `tint` multiplied each
channel.

## Draw one image into another

```jai
image_draw_image(*map, tiles, .{32, 0, 16, 16}, .{48, 80});
```

This copies the part of `tiles` that starts at 32, 0 and is 16 by 16 pixels large
to 48, 80.

With a `dst_rec` of another size the part is stretched:

- With `rotation` 0 it is smooth, as with
  [`image_resize`](image-editing.md#size-and-direction). `origin` does not count.
- With a `rotation`, each pixel takes the nearest one of `src_rec`. The part turns
  around `origin`, a point inside `dst_rec` measured from its top left corner.

For sharp pixels without a rotation, resize the part first:

```jai
part := image_from_image(tiles, .{32, 0, 16, 16});
defer unload_image(part);
image_resize_nn(*part, 64, 64);
image_draw_image(*map, part, 48, 80);
```

The form with `scale` always takes the nearest pixel. A part of `src_rec` outside
of `src` is cut off, and the rest fills all of `dst_rec`.

`src` may be the image itself. The result is as if you drew a copy of it.

## Write text

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    label, error := gen_image_color(220, 60, RAYWHITE);
    if error { print("%\n", error); return; }
    defer unload_image(label);

    image_draw_text(*label, "Level 1", 10, 8, 20, DARKBLUE);
    image_draw_text(*label, get_font_default(), "New!", .{185, 30}, .{25, 10}, -30, 20, 2, RED);
    export_image(label, "label.png");
}
```

The numbers mean the same as in [`draw_text`](fonts.md#calls), and every font works.
You can load a font without a window too.

| raylib | Jai |
| --- | --- |
| `ImageText` | `image, error := image_text(text, font_size, color);` |
| `ImageTextEx` | `image, error := image_text(font, text, font_size, spacing, tint);` |

`image_text` makes a new transparent image as large as `measure_text` says, rounded
to whole pixels. Free it with `unload_image`. An empty text gives an error. A letter
that reaches beyond the measured size is cut off, such as the j at the start of a line
in some fonts. If you need all of it, draw into a larger image.

A text covers the same pixels in an image as in the window, also when it has
[several lines](fonts.md#space-between-lines) or is turned. There are three exceptions:

- An image never filters. Each pixel takes the nearest one of the glyph. In the window
  it is the same with the filter `.POINT`, while `.BILINEAR` and smaller levels make
  the text [smooth](fonts.md#smooth-text). Load the font in the size that you draw.
- At angles other than quarter turns and at sizes that are no whole multiple of the base
  size, some pixels at the edges of strokes can differ, because graphics cards round the
  corners of a letter to 1/256 of a pixel.
- With [a font of your own](fonts.md#fill-a-font-yourself) the window shows
  `font.texture`, and an image takes `font.glyphs[i].image`. So the font needs no
  texture here, but a picture for each glyph that you draw. A letter without one is an
  error, and the letters before it stay in the image. In gray pictures, such as those
  from `load_font_data`, white is ink and black is empty.

## Which pixels a shape covers

- Pixels, circles, outlines and rectangles drop the fractions of their numbers.
- A line includes both ends and rounds them to the nearest pixel.
- A triangle covers the pixels inside and on its edges. The order of the corners
  does not matter.
- A border lies inside its rectangle.
- Turned rectangles, turned images, text and circle gradients keep fractions and cover
  the pixels whose centers are inside. At a whole multiple of the base size, each letter
  of an upright text or one after a quarter turn starts at a whole pixel instead.
- `image_draw_rectangle` with a rotation turns around `origin` inside `rec` and
  leaves that point where it is. This is raylib's rule for images. In the window,
  `draw_rectangle` puts `origin` at `rec.x, rec.y` instead.

## Good to know

- All 13 uncompressed formats work, for the image and for `src`. The image keeps
  its format.
- Drawing drops the smaller sizes from `image_mipmaps`. Add them again when you
  have finished. You can also draw into one size, with `image_level(image, 1)`.
- A shape much larger than the image takes no longer than one that fills it.

## Differences from raylib

- `ImageDrawImagePro` ignores `rotation`. Here it turns the image.
- raylib drops fractions of a channel, so gradients can be a little lower there.
- raylib shifts some lines and rectangles with negative positions by one pixel,
  leaves holes between triangles with fractions, cuts long lines short and draws
  one pixel for an empty rectangle. Here they follow the rules above.
- `ImageDrawRectangleV` drops the fractions of the position and the size one by one, also
  left of and above the image. Here a rectangle that starts there ends where position plus
  size ends. For the pixels of raylib give whole numbers.
- raylib draws nothing or something wrong for some pairs of formats. Here all of
  them work.
- A line with `thick` whose ends are the same point paints one row, `thick` pixels
  wide. raylib paints nothing.
- `ImageDrawTextPro` does nothing in raylib 6.2. Here it turns the text.
- Text in raylib's images has other places than in its window: lines are one and a half
  times the base size apart, and `spacing` grows with the size of the text. Here both
  are as in `draw_text`. A size below 10 counts as 10 without a font.
- raylib smooths a loaded font that is drawn at another size into an image. Here it
  looks as in the window with the filter `.POINT`.
- raylib paints a gray box for each letter of a font with gray glyph pictures, and
  black pixels where the soft edges of two white letters overlap. A font without a
  texture paints nothing there.
- Every drawing call that works drops the smaller sizes, also when nothing lands
  on the image. raylib keeps the old ones.

[Images in memory](pixels.md) · [Editing](image-editing.md) · [Colors](colors.md) ·
[Drawing scenario](../../verification/scenarios/image-painting.md)
