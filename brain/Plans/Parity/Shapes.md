# 2D shapes and collision tests

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#shapes) · [Public drawing API](../../../modules/mrknlib/README.md#drawing-lines-and-circles) · [Both renderers](../../../verification/scenarios/drawing.md)

R4 covers drawing into a window or render target and testing geometry without drawing.
The checks below are examples for parity review. Window coordinates use logical units.
Target coordinates use texels. Pixel examples assume one drawable pixel per unit.

## Shape textures

A check draws one white rectangle with a red atlas cell and another with a blue cell.
The first stays red. The queries identify the atlas and the blue cell.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetShapesTexture` | Missing | R4 | Select a texture and a source region for subsequent shapes. |
| `GetShapesTexture` | Missing | R4 | Return the texture that shapes currently sample. |
| `GetShapesTextureRectangle` | Missing | R4 | Report the selected region within that texture. |

## Pixels and lines

In the [line checks](../../../verification/scenarios/shapes.md) at zoom 1, the blue stroke covers columns 120 through 151 and rows 75 through 80.
A parity check compares the end pixels with raylib.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawPixel` | Partial | R4 | A 1 by 1 `draw_rectangle` covers one pixel at integer coordinates at 100% scale. |
| `DrawPixelV` | Partial | R4 | A 1 by 1 `draw_rectangle` needs a placement rule for fractional positions. |
| `DrawLine` | Partial | R4 | `draw_line` needs vector endpoints, a width of 1, and a rule for integer alignment. |
| `DrawLineV` | Partial | R4 | A unit-width `draw_line` has flat ends. Thin diagonal coverage needs comparison. |
| `DrawLineEx` | Mapped | R4 | `draw_line` accepts both endpoints and a positive stroke width. It skips zero-length segments. |
| `DrawLineStrip` | Partial | R4 | Separate `draw_line` strokes need shared endpoint handling to avoid gaps or double blending. |
| `DrawLineBezier` | Missing | R4 | Draw the eased cubic curve between two endpoints at the requested width. |
| `DrawLineDashed` | Missing | R4 | Alternate visible strokes and gaps with separate lengths along the segment. |

## Triangles

A check fills a square with two translucent triangles. The shared diagonal has the same opacity as the rest of the square.
Jai's `draw_triangle_3d` requires a 3D view with depth testing.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawTriangle` | Missing | R4 | Fill a 2D triangle from three counterclockwise vertices. |
| `DrawTriangleGradient` | Missing | R4 | Interpolate three vertex colors across the triangle. |
| `DrawTriangleLines` | Partial | R4 | Three `draw_line` strokes need a rule for shared corners. |
| `DrawTriangleLinesEx` | Partial | R4 | `draw_line` accepts the width of each edge. Thick joins need review. |
| `DrawTriangleFan` | Missing | R4 | Fill triangles that share the first point as their center. |
| `DrawTriangleStrip` | Missing | R4 | Fill successive triangles with alternating winding and two shared vertices. |

## Rectangles

The [clipping check](../../../verification/scenarios/rectangles.md) draws an 89 by 53 rectangle at (-31, -13).
Its visible area covers columns 0 through 57 and rows 0 through 39. A rotation check keeps an off-center pivot fixed.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawRectangle` | Mapped | R4 | `draw_rectangle` fills a positive area and clips it to the viewport. |
| `DrawRectangleV` | Mapped | R4 | `draw_rectangle` takes the components of the position and size vectors. |
| `DrawRectangleRec` | Mapped | R4 | `draw_rectangle` takes all four fields. It skips zero and negative sizes. |
| `DrawRectanglePro` | Partial | R4 | `draw_rectangle` covers the unrotated case. Rotation around a local pivot is missing. |
| `DrawRectangleGradientV` | Missing | R4 | Blend the top color into the bottom color along the height. |
| `DrawRectangleGradientH` | Missing | R4 | Blend the left color into the right color along the width. |
| `DrawRectangleGradientEx` | Missing | R4 | Assign four corner colors in counterclockwise order and interpolate across the fill. |
| `DrawRectangleLines` | Partial | R4 | Four `draw_rectangle` strips need single coverage at corners and on narrow rectangles. |
| `DrawRectangleLinesEx` | Partial | R4 | `draw_rectangle` can fill border strips. The width limit and corner overlap need handling. |
| `DrawRectangleRounded` | Missing | R4 | Fill a rectangle with corner arcs of the requested roundness and segment count. |
| `DrawRectangleRoundedLines` | Missing | R4 | Trace a thin border around straight edges and rounded corners. |
| `DrawRectangleRoundedLinesEx` | Missing | R4 | Continue the specified border width through each corner arc. |

## Regular polygons, circles, and sectors

A sector check fills a quarter disk. Pixels well inside the chosen quadrant take the fill color.
The other three quadrants stay clear. A full outline leaves the center clear when the stroke is thinner than the radius.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawPoly` | Missing | R4 | Fill a regular polygon given its center, side count, radius, and rotation. |
| `DrawPolyLines` | Missing | R4 | Trace the perimeter of a rotated regular polygon. |
| `DrawPolyLinesEx` | Missing | R4 | Stroke a regular polygon at the chosen width, including the closing edge. |
| `DrawCircle` | Mapped | R4 | `draw_circle` fills a disk at an integer center using pixel centers inside the radius. |
| `DrawCircleV` | Mapped | R4 | `draw_circle` accepts a fractional center and radius. |
| `DrawCircleGradient` | Missing | R4 | Blend the center color into the rim color by distance. |
| `DrawCircleSector` | Missing | R4 | Fill the angular interval with the requested number of arc segments. |
| `DrawCircleSectorLines` | Missing | R4 | Outline the arc and both straight sides of a partial disk. |
| `DrawCircleSectorLinesEx` | Missing | R4 | Stroke the sector boundary at the requested width. |
| `DrawCircleLines` | Mapped | R4 | `draw_circle_outline` with unit thickness draws inward from the outer radius. |
| `DrawCircleLinesV` | Mapped | R4 | `draw_circle_outline` accepts a vector center and a unit stroke. |
| `DrawCircleLinesEx` | Mapped | R4 | `draw_circle_outline` fills the disk when the stroke reaches the center. |

## Ellipses and rings

An ellipse check uses radii 20 and 8. A point 12 units to the right of center lies inside.
A point 12 units below lies outside. A half-ring leaves the center and the opposite half clear.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawEllipse` | Missing | R4 | Fill an ellipse with distinct horizontal and vertical radii at an integer center. |
| `DrawEllipseV` | Missing | R4 | Fill an ellipse around a fractional center. |
| `DrawEllipseLines` | Missing | R4 | Trace an ellipse at an integer center with a thin stroke. |
| `DrawEllipseLinesV` | Missing | R4 | Outline an ellipse around a vector center. |
| `DrawEllipseLinesEx` | Missing | R4 | Stroke an ellipse at the requested width along both axes. |
| `DrawRing` | Partial | R4 | `draw_circle_outline` covers a full ring. Angular limits and segment selection are missing. |
| `DrawRingLines` | Missing | R4 | Outline the inner and outer arcs and join the ends of a partial ring. |
| `DrawRingLinesEx` | Missing | R4 | Apply the requested stroke width to both arcs and the end edges. |

## Spline drawing

A check draws two joined quadratic curves with translucent strokes. The path stays continuous.
A pixel at the join has the same opacity as the corresponding pixel in raylib.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawSplineLinear` | Partial | R4 | Consecutive `draw_line` calls need matching caps and joins along the path. |
| `DrawSplineBasis` | Missing | R4 | Draw a B-spline using successive groups of four control points. |
| `DrawSplineCatmullRom` | Missing | R4 | Draw connected Catmull-Rom spans through the interior points. |
| `DrawSplineBezierQuadratic` | Missing | R4 | Join quadratic Bezier segments with one control point between anchors. |
| `DrawSplineBezierCubic` | Missing | R4 | Join cubic Bezier segments with two controls between anchors. |
| `DrawSplineSegmentLinear` | Partial | R4 | `draw_line` joins the two points with flat ends. Stroke caps need comparison. |
| `DrawSplineSegmentBasis` | Missing | R4 | Draw one B-spline span from four controls at the chosen width. |
| `DrawSplineSegmentCatmullRom` | Missing | R4 | Connect the middle two points with a curve shaped by the outer two. |
| `DrawSplineSegmentBezierQuadratic` | Missing | R4 | Draw a quadratic arc between two anchors using one control point. |
| `DrawSplineSegmentBezierCubic` | Missing | R4 | Draw a cubic arc between two anchors using two control points. |

## Spline coordinates

A midpoint check uses the quadratic Bezier points (0, 0), (2, 4), and (4, 0).
At `t = 0.5`, the curve passes through (2, 2).

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GetSplinePointLinear` | Mapped | R4 | `lerp(start, end, amount)` returns the point and continues past either end. |
| `GetSplinePointBasis` | Mapped | R4 | `b_spline_point(first, second, third, fourth, amount)` evaluates one span. |
| `GetSplinePointCatmullRom` | Mapped | R4 | `catmull_rom_point(before, start, end, after, amount)` runs from the second point to the third. |
| `GetSplinePointBezierQuadratic` | Mapped | R4 | `quadratic_bezier_point(start, control, end, amount)` returns the point on the curve. |
| `GetSplinePointBezierCubic` | Mapped | R4 | `cubic_bezier_point(start, start_control, end_control, end, amount)` returns the point on the curve. |

## Collision tests

An overlap check uses two 4 by 4 rectangles at (0, 0) and (3, 2).
The overlap starts at (3, 2) and measures 1 by 2. Moving the second rectangle to (5, 2) removes the overlap.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `CheckCollisionRecs` | Mapped | R4 | `rectangles_overlap(first, second)` is false when only edges or corners touch. |
| `CheckCollisionCircles` | Mapped | R4 | `circles_overlap(first_center, first_radius, second_center, second_radius)` includes tangent circles. |
| `CheckCollisionCircleRec` | Mapped | R4 | `circle_overlaps_rectangle(center, radius, rectangle)` includes contact on every side and corner. |
| `CheckCollisionCircleLine` | Mapped | R4 | `circle_touches_segment(center, radius, start, end)` includes tangency and both ends. Equal ends act as a point. |
| `CheckCollisionPointRec` | Mapped | R4 | `point_in_rectangle(point, rectangle)` includes the left and top edges only. |
| `CheckCollisionPointCircle` | Mapped | R4 | `point_in_circle(point, center, radius)` includes the rim. |
| `CheckCollisionPointTriangle` | Mapped | R4 | `point_in_triangle(point, a, b, c)` excludes edges and corners. Either winding works. |
| `CheckCollisionPointLine` | Mapped | R4 | `point_near_segment(point, start, end, threshold)` measures across the longer axis and excludes the threshold itself. |
| `CheckCollisionPointPoly` | Mapped | R4 | `point_in_polygon(point, vertices)` uses the even-odd rule and includes left and top edges. |
| `CheckCollisionLines` | Mapped | R4 | `segment_intersection(first_start, first_end, second_start, second_end)` returns the point and a `bool`. It also accepts segments on one line. |
| `GetCollisionRec` | Mapped | R4 | `rectangle_intersection(first, second)` returns the bounds and a `bool`. The bounds are zero without an overlap. |
