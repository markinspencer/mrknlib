# Shapes, outlines and curves

These calls draw into the window, or into a render texture after
`begin_texture_mode`. They work with both renderers and follow the
[2D camera](cameras.md#2d-camera). The names and the order of the values are
raylib's, written in lower case with underscores.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(480, 200, "Shapes");
    defer close_window();
    set_target_fps(60);

    while !window_should_close() {
        begin_drawing();
        clear_background(RAYWHITE);
        draw_circle_sector(.{80, 100}, 50, 30, 330, 0, GOLD);
        draw_rectangle_rounded(.{160, 60, 120, 80}, 0.4, 0, SKYBLUE);
        draw_rectangle_rounded_lines(.{160, 60, 120, 80}, 0.4, 0, 4, DARKBLUE);
        draw_spline_catmull_rom(.[.{280, 60}, .{310, 130}, .{360, 70}, .{410, 130}, .{440, 60}], 8, MAROON);
        end_drawing();
        reset_temporary_storage();
    }
}
```

You see a yellow circle with an open mouth on the right, a light blue box with
round corners and a dark edge, and a red curve.

## Filled shapes

| Call | What it draws |
| --- | --- |
| `draw_triangle(v1, v2, v3, color)` | A triangle. |
| `draw_triangle_fan(points, color)` | Triangles that share the first point. At least 3 points. |
| `draw_triangle_strip(points, color)` | A band. Every point forms a triangle with the two before it. At least 3 points. |
| `draw_rectangle_rounded(rec, roundness, segments, color)` | A rectangle with round corners. `roundness` goes from 0, square, to 1, as round as possible. |
| `draw_poly(center, sides, radius, rotation, color)` | A shape with equal sides, at least 3. |
| `draw_circle_sector(center, radius, start_angle, end_angle, segments, color)` | A piece of pie. |
| `draw_ring(center, inner_radius, outer_radius, start_angle, end_angle, segments, color)` | A ring or a part of one. |
| `draw_ellipse(center, radius_h, radius_v, color)`, `draw_ellipse(center_x, center_y, radius_h, radius_v, color)` | An ellipse. `radius_h` is half its width, `radius_v` half its height. |

- Angles are in degrees. 0 points to the right and larger angles turn clockwise.
- `segments` is the number of straight pieces in the arc, or in one round corner
  of a rectangle. Pass 0 and the library picks enough for a smooth edge.
- `segments` and `sides` are `int`, so the `count` of an array fits without a cast.

## Color gradients

| Call | What it draws |
| --- | --- |
| `draw_rectangle_gradient_v(x, y, width, height, top, bottom)` | A rectangle that changes color from top to bottom. |
| `draw_rectangle_gradient_h(x, y, width, height, left, right)` | A rectangle that changes color from left to right. |
| `draw_rectangle_gradient(rec, top_left, bottom_left, bottom_right, top_right)` | A rectangle with one color per corner. |
| `draw_triangle_gradient(v1, v2, v3, c1, c2, c3)` | A triangle with one color per corner. |
| `draw_circle_gradient(center, radius, inner, outer)` | A circle that changes color from the center to the edge. |

## Outlines

Each outline has two forms. Without `thick` the line is one pixel wide, also
with a camera. With `thick` it has that width and grows with the camera. A
positive `thick` grows inward from the edge, a negative one outward.

| Without `thick` | With `thick` |
| --- | --- |
| `draw_triangle_lines(v1, v2, v3, color)` | `draw_triangle_lines(v1, v2, v3, thick, color)` |
| `draw_rectangle_lines(x, y, width, height, color)` | `draw_rectangle_lines(rec, thick, color)` |
| `draw_rectangle_rounded_lines(rec, roundness, segments, color)` | `draw_rectangle_rounded_lines(rec, roundness, segments, thick, color)` |
| `draw_poly_lines(center, sides, radius, rotation, color)` | `draw_poly_lines(center, sides, radius, rotation, thick, color)` |
| `draw_circle_sector_lines(center, radius, start_angle, end_angle, segments, color)` | `draw_circle_sector_lines(center, radius, start_angle, end_angle, segments, thick, color)` |
| `draw_ring_lines(center, inner_radius, outer_radius, start_angle, end_angle, segments, color)` | `draw_ring_lines(center, inner_radius, outer_radius, start_angle, end_angle, segments, thick, color)` |
| `draw_ellipse_lines(center, radius_h, radius_v, color)`, `draw_ellipse_lines(center_x, center_y, radius_h, radius_v, color)` | `draw_ellipse_lines(center, radius_h, radius_v, thick, color)` |

With a positive `thick`, a full sector or ring still shows its straight sides, as
in raylib. Use `draw_circle_lines` for a plain circle.

## Lines and curves

| Call | What it draws |
| --- | --- |
| `draw_line_strip(points, color)` | Lines from point to point, one pixel wide. At least 2 points. |
| `draw_line_dashed(start, end, dash_size, space_size, color)` | A dashed line, one pixel wide. |
| `draw_line_bezier(start, end, thick, color)` | A curve that leaves and arrives horizontally. |

`thick` is the whole width of a curve, half of it on each side. A width of 0 or
less draws nothing. The [spline guide](splines.md) explains the kinds of curves.

| Through many points | One piece | Points |
| --- | --- | --- |
| `draw_spline_linear(points, thick, color)` | `draw_spline_segment_linear(p1, p2, thick, color)` | At least 2. The corners are pointed. |
| `draw_spline_catmull_rom(points, thick, color)` | `draw_spline_segment_catmull_rom(p1, p2, p3, p4, thick, color)` | At least 4. The curve starts at the second point and ends at the last but one. |
| `draw_spline_basis(points, thick, color)` | `draw_spline_segment_basis(p1, p2, p3, p4, thick, color)` | At least 4. |
| `draw_spline_bezier_quadratic(points, thick, color)` | `draw_spline_segment_bezier_quadratic(p1, c2, p3, thick, color)` | 3, 5, 7 and so on: point, control, point, control, point. |
| `draw_spline_bezier_cubic(points, thick, color)` | `draw_spline_segment_bezier_cubic(p1, c2, c3, p4, thick, color)` | 4, 7, 10 and so on: point, two controls, point. |

- `draw_spline_catmull_rom` and `draw_spline_basis` have round ends. All other
  curves end straight.
- Points that do not complete a Bezier piece are ignored.
- Where a wide, see-through curve bends very sharply or crosses itself, the color
  is stronger, because the curve covers itself.

## Errors

Every call returns `ok, error`. After an error nothing is drawn. The calls keep
none of your points, and there is nothing to free.

| Error | What to do |
| --- | --- |
| `Call begin_drawing() before draw_poly().` | Start a frame first. The message names the call. |
| `Call end_mode_3d() before draw_poly().` | Leave the 3D view first. |
| `The positions, sizes, angles and widths of a shape must be finite.` | One number is infinite or invalid, often after a division by 0. |
| `The points of a shape must be finite.` | The same for a list of points. |
| `draw_spline_basis() needs at least 4 points.` | Pass more points. The message names the call and the number. |
| `A shape can have at most 65536 segments or sides.` | Use a smaller number. 0 segments picks one for you. |

A shape without a size draws nothing and is not an error. The same holds for `draw_pixel`, `draw_rectangle`,
`draw_line`, `draw_circle` and `draw_circle_lines` with a number that is infinite or invalid, also with a
[shapes texture](drawing-modes.md) or a [shader](shaders.md).

## Different from raylib

- Triangles, fans, strips and triangle outlines appear in both point orders.
  raylib shows only counterclockwise ones.
- Without a camera or multisampling, a vertical `draw_line` without a thickness at a whole `x` covers
  the column of pixels that starts there. raylib covers the column to the left of it on the PC with an
  NVIDIA card that ran the checks.
- With 0 segments the number follows the size on the screen. A small circle stays
  round when a camera enlarges it. raylib shows its corners.
- `draw_rectangle_lines` with `thick` draws nothing if the width or the height is
  negative. raylib draws displaced pieces.
- `draw_line_dashed` draws a solid line if `space_size` is 0 or less, or if a dash
  and its space are shorter than a pixel. raylib can loop forever.
- `draw_spline_linear` joins its segments with pointed corners. raylib leaves a
  notch at each corner unless it is built with `SUPPORT_SPLINE_MITERS`. A turn
  back with less than about 11 degrees between the segments ends square, so the
  point cannot grow without limit.
- The round ends of a see-through curve have the color of the curve. raylib's
  cover it a second time and look stronger. With a
  [shapes texture](drawing-modes.md#fill-shapes-with-a-texture) they do so here too.
