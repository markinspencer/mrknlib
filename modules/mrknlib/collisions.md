# Rectangles, rays and collision tests

These calls test geometry without drawing it. They take plain values,
allocate nothing and work without a window. Every length uses the same unit
as the coordinates. The first part is about 2D, where Y points down as in drawing.
[Spheres, boxes and rays in 3D](#spheres-boxes-and-rays-in-3d) follow after it.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    player := Rectangle.{0, 0, 4, 4};
    wall := Rectangle.{3, 2, 4, 4};
    if check_collision_recs(player, wall) {
        print("%\n", get_collision_rec(player, wall));
    }
    print("%\n", check_collision_circle_rec(.{-3, 2}, 3, player));
}
```

This prints `{3, 2, 1, 2}` and `true`.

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
| `check_collision_recs(rec1, rec2)` | The rectangles share some area |
| `check_collision_circles(center1, radius1, center2, radius2)` | The distance is at most the sum of the radii |
| `check_collision_circle_rec(center, radius, rec)` | The nearest point of the rectangle is at most `radius` away |
| `check_collision_circle_line(center, radius, p1, p2)` | The nearest point of the segment is at most `radius` away |
| `check_collision_point_rec(point, rec)` | The point is inside, on the left edge or on the top edge |
| `check_collision_point_circle(point, center, radius)` | The distance is at most `radius` |
| `check_collision_point_triangle(point, p1, p2, p3)` | The point is strictly inside. The corners can run either way round. |
| `check_collision_point_line(point, p1, p2, threshold)` | The point is beside the segment and closer than `threshold`. See below. |
| `check_collision_point_poly(point, points)` | The point is inside, on a left edge or on a top edge |
| `hit, point := check_collision_lines(start1, end1, start2, end2)` | The segments share a point, which is the second result |

`get_collision_rec(rec1, rec2)` returns the area that two rectangles share. It
is all zeros when they share none. The point of `check_collision_lines` is zero
when there is no hit. Both are finite otherwise.

The names and the order of the arguments are raylib's, written in lower case
with underscores.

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

`check_collision_point_line` follows raylib and does not measure the shortest
distance. If the segment is wider than tall it measures straight up or down.
Otherwise it measures left or right. The distance must be less than
`threshold`, so a threshold of 0 never hits. The point must also lie between
the two ends along the longer axis, ends included. On a 45 degree slope a
threshold of 2 reaches about 1.41 units from the line. The threshold is a whole
number as in raylib or a `float32`.

Use `check_collision_circle_line(point, radius, p1, p2)` for the shortest
distance with round ends.

## Polygons and segments

`points` is an array of `Vector2` in order around the outline. Either direction
works. The last vertex joins the first, and repeating the first vertex at the
end changes nothing. Fewer than three vertices contain nothing. If the outline
crosses itself, an area enclosed twice is outside.

Segments on the same line intersect if they share any point. When they share a
stretch, the result is the shared point nearest to `start1`. A segment
with equal ends acts as a point. The result always lies within the bounds of
both segments.

## Unusual input

| Input | Result |
| --- | --- |
| A NaN or infinity in any argument | False |
| Negative width, height, radius or threshold | False |
| Zero radius | Acts as a point |
| Zero width or height | Contains no point and gives no intersection. `check_collision_recs` is still true when it lies strictly inside the other rectangle, as in raylib. |
| Triangle with no area | False |
| Equal ends in `check_collision_point_line` | True closer than `threshold` in any direction |

## Precision

The right edge is `x + width` rounded to `float32`, and the bottom edge
follows the same rule. A tile placed at `x + width` therefore touches its
neighbor without overlapping it. From 16777216 upwards `float32` skips odd
numbers, so a width of 1 can round away.

Circle tests also round distances to `float32`. `check_collision_point_line` rounds
the distances from the segment's start. A gap of about one part in ten million of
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
| Threshold | Whole number | Whole number or `float32` |

Contacts at decimal coordinates can also differ from raylib by the last
`float32` digit.

See the [collision scenario](../../verification/scenarios/collisions.md) for the checks.

## Spheres, boxes and rays in 3D

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ball := Vector3.{0, 2, 0};
    crate := BoundingBox.{min = .{-1, 0, -1}, max = .{1, 1, 1}};
    print("%\n", check_collision_box_sphere(crate, ball, 1));

    ray := Ray.{position = .{0, 5, 0}, direction = .{0, -1, 0}};
    collision := get_ray_collision_box(ray, crate);
    if collision.hit print("% % %\n", collision.distance, collision.point, collision.normal);
}
```

This prints `true` and `4 {0, 1, 0} {0, 1, 0}`. The ball touches the crate, and the
ray meets its top after 4 units.

| Call | Hits when |
| --- | --- |
| `check_collision_spheres(center1, radius1, center2, radius2)` | The distance is at most the sum of the radii |
| `check_collision_boxes(box1, box2)` | The boxes share a point. A common side, edge or corner is enough, unlike with rectangles. |
| `check_collision_box_sphere(box, center, radius)` | The nearest point of the box is at most `radius` away |
| `get_ray_collision_sphere(ray, center, radius)` | The ray meets the sphere |
| `get_ray_collision_box(ray, box)` | The ray meets the box |
| `get_ray_collision_triangle(ray, p1, p2, p3)` | The ray meets the triangle, from either side |
| `get_ray_collision_quad(ray, p1, p2, p3, p4)` | The ray meets the triangle `p1`, `p2`, `p4` or `p2`, `p3`, `p4`. Give the corners in order around the outline. |
| `get_ray_collision_mesh(ray, mesh, transform)` | The ray meets a triangle of the [mesh](#rays-at-a-mesh). `transform` is the matrix with which you draw it. |

The first three return `bool`, the others a `RayCollision`.
`get_mesh_bounding_box(mesh)` returns the smallest `BoundingBox` around all vertices of a mesh.

`BoundingBox` holds the corners `min` and `max`. The sides are parallel to the axes. For
a cube that you draw with `draw_cube(position, size, color)` this is the box:

```jai
box := BoundingBox.{position - size / 2, position + size / 2};
```

### What a ray hits

`RayCollision` describes the first hit. Without a hit all its fields are zero.

| Field | Meaning |
| --- | --- |
| `hit` | True when the ray meets the object |
| `distance` | The way to the hit, counted in lengths of `ray.direction`. With a direction of length 1 it is the distance. |
| `point` | Where the ray meets the surface. In mathematics this is `ray.position + ray.direction * distance`. Use `point` instead of that sum, because the rounded `distance` can miss the surface. |
| `normal` | The direction in which the surface faces, with length 1 |

The direction of a ray can have any length except 0. The one from
`get_screen_to_world_ray` has length 1. To find what the mouse points at, test every
object and keep the hit with the smallest `distance`:

```jai
ray := get_screen_to_world_ray(get_mouse_position(), camera);
nearest: RayCollision;
for box: boxes {
    collision := get_ray_collision_box(ray, box);
    if collision.hit && (!nearest.hit || collision.distance < nearest.distance) nearest = collision;
}
```

| Ray | Result |
| --- | --- |
| Points away from the object | No hit |
| Starts inside a sphere or a box | Hits the inner side. `normal` points inward. |
| Starts on the surface of a sphere or a box and goes in | Hit at distance 0 |
| Starts on the surface and goes out | No hit |
| Only touches a sphere, or an edge or corner of a box | Hit |
| Runs exactly along a side of a box | No hit |
| Meets an edge or a corner of a box exactly | Hit. `normal` lies between the sides that the ray enters there. |
| Meets an edge or a corner of a triangle | Hit |
| Starts on a triangle, or so close that `distance` would be 0.000001 or less | No hit |
| Runs in the plane of a triangle | No hit |

The normal of a triangle points to the side from which its corners run
counterclockwise, also if the ray comes from the other side. Neighboring triangles
have no gap at a shared edge or corner, so no ray passes between them. The same goes for
the two halves of a quad. In a folded quad the nearer half counts.

### Rays at a mesh

```jai
ground := gen_mesh_plane(10, 10, 4, 4);
pose := matrix_translate(0, 2, 0);
collision := get_ray_collision_mesh(.{.{1, 5, 1}, .{0, -1, 0}}, ground, pose);
box := get_mesh_bounding_box(ground);
```

Now `collision` has the distance 3, the point (1, 2, 1) and the normal (0, 1, 0), and
`box` reaches from (-5, 0, -5) to (5, 0, 5). The box knows no matrix. It belongs to the mesh
as its `vertices` say.

- The nearest triangle counts, from both sides. The [table above](#what-a-ray-hits) says
  when a ray hits one. `point` and `normal` are in the world, after `transform`.
- Both calls read `mesh.vertices` in memory, and the ray also `mesh.indices`. Keep the arrays
  of a mesh you made yourself as long as you use them here. `update_mesh_buffer` does not
  change them, and `anim_vertices` does not count.
- A mesh without vertices is never hit, and its box is zero. The same goes for a mesh
  after `unload_mesh`, also if its arrays are yours. Triangles without all three corners
  in the arrays are left out.
- A ray tests every triangle. On one PC, 1000 triangles took 0.6 ms in a normal build
  and 0.03 ms with `-o`. With many meshes, test a box around each of them first.

### Unusual input in 3D

| Input | Result |
| --- | --- |
| A NaN or infinity in any argument | No hit |
| Negative radius | No hit |
| A box with a coordinate of `min` above that of `max` | No hit. Sort the coordinates first if yours can be swapped. |
| Zero radius | Acts as a point. The normal of a ray hit is zero. |
| A box without thickness | Works like a flat plate |
| A direction of zero | No hit |
| A triangle whose corners lie on one line | No hit |
| A hit farther away than a `float32` can hold | No hit |

A contact written in decimals can go either way, because values such as 0.1 have no exact
`float32` form. This also decides whether a ray that starts on a surface starts
just inside or just outside.

The 3D tests with rays use `float64` inside and return `float32`. These limits remain:

- A ray that passes the rim of an object can hit or miss if it is closer to the rim than about
  one part in 10^15 of the distance from its start. This includes a ray that only just touches
  a sphere.
- Two hits whose distances round to the same `float32` look equally far away. At a distance
  of 100 this happens to surfaces closer together than about 0.00001. A quad compares its own
  halves before rounding.
- A triangle about 10^16 times as long as it is wide can count as a line.

### Differences from raylib in 3D

| Input | raylib 6.2 | Here |
| --- | --- | --- |
| Direction of another length than 1 at a sphere | Wrong distance and point | Correct, as for boxes and triangles |
| Sphere far from the start of the ray | Rounded. From 10,000 units away a ray that passes a sphere of radius 1 by half a unit hits it. | Measured with `float64` |
| Ray that starts on a side of a box and goes out | Hit on the opposite side with a negative distance | No hit |
| Hit on a side of a box close to an edge, within about 0.25% of its size | Normal between two sides | Normal of the side that the ray enters |
| Box without thickness | The normal always points to the negative side of the axis, and a ray in its plane hits | The normal faces the ray, and a ray in its plane does not hit |
| Box with swapped corners | A ray can hit, with a wrong normal or a negative distance. The other tests can hit too. | No hit |
| Direction of zero | Can hit a box, with an infinite distance, and hits a sphere from inside, at a wrong point | No hit |
| Triangle or quad that is small, very thin or seen almost from its edge, or a short direction | No hit if twice the area of the triangle, as seen along the ray, times the length of the direction is below 0.000001. For a direction of length 1 this leaves out triangles with sides up to about 0.001. | Hit |
| Ray through an edge that two triangles share, such as the one between the halves of a quad | Can pass between them | Hit |
| Mesh whose `triangle_count` is larger than its arrays | Reads past their end | The missing triangles are left out |
| Mesh after `unload_mesh` | Reads memory that is already free | No hit, and a box of zero |
| Folded quad | The first half counts, even if the other one is nearer | The nearer half counts |
| Negative radius | Counts as positive near a box and for a ray from outside, and is added as negative for two spheres | No hit |
| NaN or infinity | Can hit | No hit |
| Coordinates near `1e30` or `1e-30` | Overflow or round to zero, so tests hit or miss wrongly | Calculated with `float64`, within the limits above |
| No hit | A box fills in `distance`, `point` and `normal` anyway | All fields are zero |

See the [3D collision scenario](../../verification/scenarios/collisions-3d.md) for the checks.
