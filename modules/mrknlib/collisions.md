# Rectangles and collision tests

These calls test 2D geometry without drawing it. They take plain values,
allocate nothing and work without a window. Every length uses the same unit
as the coordinates. Y points down, as in drawing.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    player := Rectangle.{0, 0, 4, 4};
    wall := Rectangle.{3, 2, 4, 4};
    overlap, hit := rectangle_intersection(player, wall);
    print("% %\n", hit, overlap);
    print("%\n", circle_overlaps_rectangle(.{-3, 2}, 3, player));
}
```

This prints `true {3, 2, 1, 2}` and `true`.

## Rectangle

`Rectangle` holds `x`, `y`, `width` and `height` as `float32`. All four
default to zero. `x` and `y` are the top left corner. There is no type for a
circle, segment or triangle. Pass the center, radius or points.

With open imports of both `mrknlib` and Jacket's `Windows`, an old call to
`Rectangle(dc, 0, 0, 1, 1)` now tries to call the mrknlib type. Qualify
the Windows import and pass your device context to the Windows procedure.

```jai
#import "mrknlib";
Win :: #import "Windows";

draw_box :: (dc: Win.HDC) {
    Win.Rectangle(dc, 0, 0, 1, 1);
}
```

You can also keep `Windows` open, import `mrknlib :: #import "mrknlib";`
and write `mrknlib.Rectangle` for the type. `Basic` and `Math` do not clash.

## Procedures

| Call | True when |
| --- | --- |
| `point_in_rectangle(point, rectangle)` | The point is inside, on the left edge or on the top edge |
| `rectangles_overlap(first, second)` | The rectangles share some area |
| `rectangle_intersection(first, second)` | The same, and returns the shared `Rectangle` first |
| `point_in_circle(point, center, radius)` | The distance is at most `radius` |
| `circles_overlap(first_center, first_radius, second_center, second_radius)` | The distance is at most the sum of the radii |
| `circle_overlaps_rectangle(center, radius, rectangle)` | The nearest point of the rectangle is at most `radius` away |
| `circle_touches_segment(center, radius, start, end)` | The nearest point of the segment is at most `radius` away |
| `point_near_segment(point, start, end, threshold)` | The point is beside the segment and closer than `threshold`. See below. |
| `point_in_triangle(point, a, b, c)` | The point is strictly inside. The corners can run either way round. |
| `point_in_polygon(point, vertices)` | The point is inside, on a left edge or on a top edge |
| `segment_intersection(first_start, first_end, second_start, second_end)` | The segments share a point, which is returned first as a `Vec2` |

`rectangle_intersection` and `segment_intersection` return a value and a
`bool`. The value is zero when the `bool` is false and finite when it is true.

## Which edges count

The rule differs between tests. These rules match raylib, apart from a few
contacts listed under [Differences from raylib](#differences-from-raylib).

| Contact | Result |
| --- | --- |
| Rectangles that share only an edge or corner | No overlap |
| Point on the left or top edge of a rectangle, or its top left corner | Inside |
| Point on the right or bottom edge, or any other corner | Outside |
| Point on the rim of a circle | Inside |
| Circles that touch at one point | Overlap |
| Circle that touches an edge or corner of a rectangle, on any side | Overlap |
| Circle that touches a segment or one of its ends | Touch |
| Point on an edge or corner of a triangle | Outside |
| Point on a polygon edge with the inside to its right, or on a flat edge with the inside below | Inside |
| Point on any other polygon edge | Outside. A corner can be either. |
| Segments that meet at an end | Intersect |

Rectangles laid side by side never share a point. Neither do polygons with a
common edge. A point on the common edge of two triangles is in neither.

## Point near a segment

`point_near_segment` follows raylib and does not measure the shortest
distance. If the segment is wider than tall it measures straight up or down.
Otherwise it measures left or right. The distance must be less than
`threshold`, so a threshold of 0 never hits. The point must also lie between
the two ends along the longer axis, ends included. On a 45 degree slope a
threshold of 2 reaches about 1.41 units from the line.

Use `circle_touches_segment(point, radius, start, end)` for the shortest
distance with round ends.

## Polygons and segments

`vertices` is an array of `Vec2` in order around the outline. Either direction
works. The last vertex joins the first, and repeating the first vertex at the
end changes nothing. Fewer than three vertices contain nothing. If the outline
crosses itself, an area enclosed twice is outside.

Segments on the same line intersect if they share any point. When they share a
stretch, the result is the shared point nearest to `first_start`. A segment
with equal ends acts as a point. The result always lies within the bounds of
both segments.

## Unusual input

| Input | Result |
| --- | --- |
| A NaN or infinity in any argument | False |
| Negative width, height, radius or threshold | False |
| Zero radius | Acts as a point |
| Zero width or height | Contains no point and gives no intersection. `rectangles_overlap` is still true when it lies strictly inside the other rectangle, as in raylib. |
| Triangle with no area | False |
| Equal ends in `point_near_segment` | True closer than `threshold` in any direction |

## Precision

The right edge is `x + width` rounded to `float32`, and the bottom edge
follows the same rule. A tile placed at `x + width` therefore touches its
neighbor without overlapping it. From 16777216 upwards `float32` skips odd
numbers, so a width of 1 can round away.

Circle tests also round distances to `float32`. `point_near_segment` rounds the
distances from the segment's start. A gap of about one part in ten million of
such a distance can go either way. Values such as 0.1 have no exact `float32`
form, so a contact written in decimals can go either way too. Leave a small
margin if it matters.

Large and small coordinates do not overflow. Triangle, polygon and
segment tests use `float64` inside.

`float64` also decides whether two segments lie on the same line. Parallel
segments closer together than about one part in 10^15 of their coordinates can
count as the same line. An overlap that depends on such a small detail can be
missed. At coordinates around 1000 that is a gap of 1e-12.

## Differences from raylib

| Input | raylib 6.2 | Here |
| --- | --- | --- |
| NaN | Can hit. `GetCollisionRec` can return one of the inputs. | False |
| Infinite width or height | Contains points | False |
| Negative radius | Tested as positive for one circle and added as negative for two | False |
| Negative width or height | Can hit in `CheckCollisionRecs` and `CheckCollisionCircleRec` | False |
| Coordinates near `1e30` or `1e-30` | Circle tests overflow or round to zero and can hit | Compared correctly |
| Circle near a distant rectangle | Rounds the rectangle's center. At x = 16777216 it can be wrong by a unit. | Measures from the edges |
| Circle tangent to a slope | Can miss, as at (1, 3) with radius 2 on the segment (-6, -3) to (0, 5) | Touch |
| Point on a triangle edge | Some edges count, as with (3, 0) in (3, -1), (3, 5), (-4, 5) | Outside |
| Segments shorter than about 0.0003 | Can be treated as parallel or as points | Tested as segments |
| Segments with an identical end | Can miss with decimal coordinates | Intersect |
| Segments on the same line | No collision | Intersect if they share a point |
| Equal ends in `CheckCollisionPointLine` | Never hits | Acts as a point |
| Threshold | Whole number | `float32` |

Contacts at decimal coordinates can also differ from raylib by the last
`float32` digit.

## raylib to Jai

| raylib | Jai |
| --- | --- |
| `Rectangle` | `Rectangle` |
| `CheckCollisionRecs` | `rectangles_overlap(first, second)` |
| `CheckCollisionCircles` | `circles_overlap(first_center, first_radius, second_center, second_radius)` |
| `CheckCollisionCircleRec` | `circle_overlaps_rectangle(center, radius, rectangle)` |
| `CheckCollisionCircleLine` | `circle_touches_segment(center, radius, start, end)` |
| `CheckCollisionPointRec` | `point_in_rectangle(point, rectangle)` |
| `CheckCollisionPointCircle` | `point_in_circle(point, center, radius)` |
| `CheckCollisionPointTriangle` | `point_in_triangle(point, a, b, c)` |
| `CheckCollisionPointLine` | `point_near_segment(point, start, end, threshold)` |
| `CheckCollisionPointPoly` | `point_in_polygon(point, vertices)` |
| `CheckCollisionLines` | `point, hit := segment_intersection(first_start, first_end, second_start, second_end)` |
| `GetCollisionRec` | `overlap, hit := rectangle_intersection(first, second)` |

See the [collision scenario](../../verification/scenarios/collisions.md) for the checks.
