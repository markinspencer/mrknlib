# 2D shapes and collision tests

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#shapes) · [Shapes](../../../modules/mrknlib/shapes.md) · [Drawing modes](../../../modules/mrknlib/drawing-modes.md) · [Collisions](../../../modules/mrknlib/collisions.md)

[What the columns mean](../Parity.md#coverage-rules). The guides list what a call does differently than in raylib.
Each table begins with results that the checks expect. Positions are pixels of the window or of the render texture.

## Shape textures

Guide: [fill shapes with a texture](../../../modules/mrknlib/drawing-modes.md#fill-shapes-with-a-texture)

A check draws one white rectangle with a red atlas cell and another with a blue cell.
The first stays red. The queries identify the atlas and the blue cell.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `SetShapesTexture` | `set_shapes_texture(texture, source)` | Both | R4 | |
| `GetShapesTexture` | `get_shapes_texture()` | Both | R4 | |
| `GetShapesTextureRectangle` | `get_shapes_texture_rectangle()` | Both | R4 | |

## Pixels and lines

Guide: [lines and curves](../../../modules/mrknlib/shapes.md#lines-and-curves)

In the [line checks](../../../verification/scenarios/shapes.md) at zoom 1, the blue stroke covers columns 120 through 151 and rows 75 through 80.
No check here compares thin lines with raylib pixel by pixel yet.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawPixel` | `draw_pixel(x, y, color)` | Both | R4 | |
| `DrawPixelV` | `draw_pixel(position, color)` | Both | R4 | |
| `DrawLine` | `draw_line(start_x, start_y, end_x, end_y, color)` | Both | R4 | |
| `DrawLineV` | `draw_line(start, end, color)` | Both | R4 | |
| `DrawLineEx` | `draw_line(start, end, thick, color)` | Both | R4 | |
| `DrawLineStrip` | `draw_line_strip(points, color)` | Both | R4 | |
| `DrawLineBezier` | `draw_line_bezier(start, end, thick, color)` | Both | R4 | |
| `DrawLineDashed` | `draw_line_dashed(start, end, dash_size, space_size, color)` | Both | R4 | |

## Triangles

A check fills a square with two translucent triangles. The shared diagonal has the same opacity as the rest of the square.
Triangles, fans and strips appear in both point orders.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawTriangle` | `draw_triangle(v1, v2, v3, color)` | Both | R4 | |
| `DrawTriangleGradient` | `draw_triangle_gradient(v1, v2, v3, c1, c2, c3)` | Both | R4 | |
| `DrawTriangleLines` | `draw_triangle_lines(v1, v2, v3, color)` | Both | R4 | |
| `DrawTriangleLinesEx` | `draw_triangle_lines(v1, v2, v3, thick, color)` | Both | R4 | |
| `DrawTriangleFan` | `draw_triangle_fan(points, color)` | Both | R4 | |
| `DrawTriangleStrip` | `draw_triangle_strip(points, color)` | Both | R4 | |

## Rectangles

The [clipping check](../../../verification/scenarios/rectangles.md) draws an 89 by 53 rectangle at (-31, -13).
Its visible area covers columns 0 through 57 and rows 0 through 39. A rotation check keeps an off-center pivot fixed.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawRectangle` | `draw_rectangle(x, y, width, height, color)` | Both | R4 | |
| `DrawRectangleV` | `draw_rectangle(position, size, color)` | Both | R4 | |
| `DrawRectangleRec` | `draw_rectangle(rec, color)` | Both | R4 | |
| `DrawRectanglePro` | `draw_rectangle(rec, origin, rotation, color)` | Both | R4 | |
| `DrawRectangleGradientV` | `draw_rectangle_gradient_v(x, y, width, height, top, bottom)` | Both | R4 | |
| `DrawRectangleGradientH` | `draw_rectangle_gradient_h(x, y, width, height, left, right)` | Both | R4 | |
| `DrawRectangleGradientEx` | `draw_rectangle_gradient(rec, top_left, bottom_left, bottom_right, top_right)` | Both | R4 | |
| `DrawRectangleLines` | `draw_rectangle_lines(x, y, width, height, color)` | Both | R4 | |
| `DrawRectangleLinesEx` | `draw_rectangle_lines(rec, thick, color)` | Both | R4 | |
| `DrawRectangleRounded` | `draw_rectangle_rounded(rec, roundness, segments, color)` | Both | R4 | |
| `DrawRectangleRoundedLines` | `draw_rectangle_rounded_lines(rec, roundness, segments, color)` | Both | R4 | |
| `DrawRectangleRoundedLinesEx` | `draw_rectangle_rounded_lines(rec, roundness, segments, thick, color)` | Both | R4 | |

## Regular polygons, circles, and sectors

A sector check fills a quarter disk. Pixels well inside the chosen quadrant take the fill color.
The other three quadrants stay clear. A full outline leaves the center clear when the stroke is thinner than the radius.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawPoly` | `draw_poly(center, sides, radius, rotation, color)` | Both | R4 | |
| `DrawPolyLines` | `draw_poly_lines(center, sides, radius, rotation, color)` | Both | R4 | |
| `DrawPolyLinesEx` | `draw_poly_lines(center, sides, radius, rotation, thick, color)` | Both | R4 | |
| `DrawCircle` | `draw_circle(center_x, center_y, radius, color)` | Both | R4 | |
| `DrawCircleV` | `draw_circle(center, radius, color)` | Both | R4 | |
| `DrawCircleGradient` | `draw_circle_gradient(center, radius, inner, outer)` | Both | R4 | |
| `DrawCircleSector` | `draw_circle_sector(center, radius, start_angle, end_angle, segments, color)` | Both | R4 | |
| `DrawCircleSectorLines` | `draw_circle_sector_lines(center, radius, start_angle, end_angle, segments, color)` | Both | R4 | |
| `DrawCircleSectorLinesEx` | `draw_circle_sector_lines(center, radius, start_angle, end_angle, segments, thick, color)` | Both | R4 | |
| `DrawCircleLines` | `draw_circle_lines(center_x, center_y, radius, color)` | Both | R4 | |
| `DrawCircleLinesV` | `draw_circle_lines(center, radius, color)` | Both | R4 | |
| `DrawCircleLinesEx` | `draw_circle_lines(center, radius, thick, color)` | Both | R4 | |

## Ellipses and rings

An ellipse check uses radii 20 and 8. A point 12 units to the right of center lies inside.
A point 12 units below lies outside. A half-ring leaves the center and the opposite half clear.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawEllipse` | `draw_ellipse(center_x, center_y, radius_h, radius_v, color)` | Both | R4 | |
| `DrawEllipseV` | `draw_ellipse(center, radius_h, radius_v, color)` | Both | R4 | |
| `DrawEllipseLines` | `draw_ellipse_lines(center_x, center_y, radius_h, radius_v, color)` | Both | R4 | |
| `DrawEllipseLinesV` | `draw_ellipse_lines(center, radius_h, radius_v, color)` | Both | R4 | |
| `DrawEllipseLinesEx` | `draw_ellipse_lines(center, radius_h, radius_v, thick, color)` | Both | R4 | |
| `DrawRing` | `draw_ring(center, inner_radius, outer_radius, start_angle, end_angle, segments, color)` | Both | R4 | |
| `DrawRingLines` | `draw_ring_lines(center, inner_radius, outer_radius, start_angle, end_angle, segments, color)` | Both | R4 | |
| `DrawRingLinesEx` | `draw_ring_lines(center, inner_radius, outer_radius, start_angle, end_angle, segments, thick, color)` | Both | R4 | |

## Spline drawing

Guide: [curves](../../../modules/mrknlib/shapes.md#lines-and-curves)

A check draws two joined quadratic curves with translucent strokes. The path stays continuous.
A pixel at the join has the same opacity as the corresponding pixel in raylib.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawSplineLinear` | `draw_spline_linear(points, thick, color)` | Both | R4 | |
| `DrawSplineBasis` | `draw_spline_basis(points, thick, color)` | Both | R4 | |
| `DrawSplineCatmullRom` | `draw_spline_catmull_rom(points, thick, color)` | Both | R4 | |
| `DrawSplineBezierQuadratic` | `draw_spline_bezier_quadratic(points, thick, color)` | Both | R4 | |
| `DrawSplineBezierCubic` | `draw_spline_bezier_cubic(points, thick, color)` | Both | R4 | |
| `DrawSplineSegmentLinear` | `draw_spline_segment_linear(p1, p2, thick, color)` | Both | R4 | |
| `DrawSplineSegmentBasis` | `draw_spline_segment_basis(p1, p2, p3, p4, thick, color)` | Both | R4 | |
| `DrawSplineSegmentCatmullRom` | `draw_spline_segment_catmull_rom(p1, p2, p3, p4, thick, color)` | Both | R4 | |
| `DrawSplineSegmentBezierQuadratic` | `draw_spline_segment_bezier_quadratic(p1, c2, p3, thick, color)` | Both | R4 | |
| `DrawSplineSegmentBezierCubic` | `draw_spline_segment_bezier_cubic(p1, c2, c3, p4, thick, color)` | Both | R4 | |

## Spline coordinates

Guide: [points on curves](../../../modules/mrknlib/splines.md)

A midpoint check uses the quadratic Bezier points (0, 0), (2, 4), and (4, 0).
At `t = 0.5`, the curve passes through (2, 2).

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GetSplinePointLinear` | `get_spline_point_linear(start, end, t)` | Both | R4 | |
| `GetSplinePointBasis` | `get_spline_point_basis(p1, p2, p3, p4, t)` | Both | R4 | |
| `GetSplinePointCatmullRom` | `get_spline_point_catmull_rom(p1, p2, p3, p4, t)` | Both | R4 | |
| `GetSplinePointBezierQuadratic` | `get_spline_point_bezier_quadratic(p1, c2, p3, t)` | Both | R4 | |
| `GetSplinePointBezierCubic` | `get_spline_point_bezier_cubic(p1, c2, c3, p4, t)` | Both | R4 | |

## Collision tests

Guide: [collisions](../../../modules/mrknlib/collisions.md)

An overlap check uses two 4 by 4 rectangles at (0, 0) and (3, 2).
The overlap starts at (3, 2) and measures 1 by 2. Moving the second rectangle to (5, 2) removes the overlap.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `CheckCollisionRecs` | `check_collision_recs(rec1, rec2)` | Both | R4 | |
| `CheckCollisionCircles` | `check_collision_circles(center1, radius1, center2, radius2)` | Both | R4 | |
| `CheckCollisionCircleRec` | `check_collision_circle_rec(center, radius, rec)` | Both | R4 | |
| `CheckCollisionCircleLine` | `check_collision_circle_line(center, radius, p1, p2)` | Both | R4 | |
| `CheckCollisionPointRec` | `check_collision_point_rec(point, rec)` | Both | R4 | |
| `CheckCollisionPointCircle` | `check_collision_point_circle(point, center, radius)` | Both | R4 | |
| `CheckCollisionPointTriangle` | `check_collision_point_triangle(point, p1, p2, p3)` | Both | R4 | |
| `CheckCollisionPointLine` | `check_collision_point_line(point, p1, p2, threshold)` | Both | R4 | `threshold` can also be a `float32`. |
| `CheckCollisionPointPoly` | `check_collision_point_poly(point, points)` | Both | R4 | |
| `CheckCollisionLines` | `check_collision_lines(start1, end1, start2, end2)` | Both | R4 | The second result is the point. |
| `GetCollisionRec` | `get_collision_rec(rec1, rec2)` | Both | R4 | |
