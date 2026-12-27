# Shapes in 3D

These calls draw cubes, balls, cylinders and floors in a 3D view, between
`begin_mode_3d(camera)` and `end_mode_3d()`. You need no mesh and no texture. The
names and the order of the values are raylib's.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "A cube and a ball");
    defer close_window();
    set_target_fps(60);
    camera := Camera3D.{position = .{4, 5, 8}};

    while !window_should_close() {
        reset_temporary_storage();
        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_3d(camera);
        draw_grid(10, 1);
        draw_cube(.{-1, 0.5, 0}, 1, 1, 1, MAROON);
        draw_sphere(.{1, 0.5, 0}, 0.5, GOLD);
        end_mode_3d();
        draw_text("My first 3D program", 10, 10, 20, DARKGRAY);
        end_drawing();
    }
}
```

[Shapes in 3D](../../examples/shapes_3d.jai) shows every shape of this page.
[Cubes and balls](../../examples/cubes_and_balls.jai) is a small game. The [camera guide](cameras.md#3d-camera) explains the camera and how to
move it. X points right, Y points up and Z points toward you.

## Solid shapes

| Call | What it draws |
| --- | --- |
| `draw_cube(position, width, height, length, color)`, `draw_cube(position, size, color)` | A box. `position` is its middle. `width` goes along X, `height` along Y and `length` along Z. |
| `draw_sphere(center, radius, color)` | A ball with 16 rings and 16 slices. |
| `draw_sphere(center, radius, rings, slices, color)` | A ball with your number of rings from top to bottom and slices around it. More of them make it rounder. |
| `draw_cylinder(position, radius_top, radius_bottom, height, sides, color)` | An upright cylinder. `position` is the middle of its base, not of its height. |
| `draw_cylinder(start, end, start_radius, end_radius, sides, color)` | A cylinder from one point to another, in any direction. |
| `draw_capsule(start, end, radius, rings, slices, color)` | A cylinder with round ends. `start` and `end` are the centers of these ends, so the capsule reaches one `radius` farther. `rings` counts for each end. |
| `draw_plane(center, size, color)` | A flat floor. `size.x` goes along X and `size.y` along Z. You see it only from above. |
| `draw_triangle_strip_3d(points, color)` | Triangles in a row. Each point after the second makes a triangle with the two points before it. You see them from the side where the first three points run counterclockwise. |

A cylinder with a radius of 0 at one end is a cone. With 4 sides it is a pyramid.
`draw_cylinder(.{0, 0, 0}, 0, 1, 2, 4, GOLD)` is a pyramid of height 2.

- What is nearer to the camera covers what is behind it, in any order of the
  calls.
- Shapes have one color without light and shadow.
- You see a solid shape only from outside. From inside a cube you look through
  its walls.
- A color with `a` below 255 lets show through what you drew before. Draw such
  shapes last, the farthest first. This needs the Vulkan renderer.

## Lines

| Call | What it draws |
| --- | --- |
| `draw_cube_wires(position, width, height, length, color)`, `draw_cube_wires(position, size, color)` | The 12 edges of a box. |
| `draw_sphere_wires(center, radius, rings, slices, color)` | The edges of all triangles of a ball. |
| `draw_cylinder_wires(position, radius_top, radius_bottom, height, sides, color)`, `draw_cylinder_wires(start, end, start_radius, end_radius, sides, color)` | Both rims of a cylinder and the lines between them. |
| `draw_capsule_wires(start, end, radius, rings, slices, color)` | The edges of all triangles of a capsule. |
| `draw_circle_3d(center, radius, rotation_axis, rotation_angle, color)` | A circle of 36 lines. It stands upright and faces Z. `rotation_angle` turns it around the axis, in degrees. |
| `draw_ray(ray, color)` | A line from `ray.position`, 10,000 times as long as `ray.direction`. |
| `draw_point_3d(position, color)` | A line of length 0.1 along Z. From far away it looks like a point. |

- Lines are one pixel wide at every distance.
- What is behind a solid shape stays hidden. To show the edges of a solid shape,
  draw it and then its lines with the same values. The lines and the surface lie
  in the same place, so some lines can look dotted.
- For a circle on the floor, turn it by 90 degrees around X:
  `draw_circle_3d(center, 2, .{1, 0, 0}, 90, RED)`.
- The values of `get_screen_to_world_ray` fit `draw_ray`. Look at the ray from
  another camera. From its own camera it has no
  visible length.

## Grid

`draw_grid(slices, spacing)` draws a floor of lines around the origin, at height 0. `slices`
is the number of cells along one side and `spacing` the size of a cell. An odd
number draws one cell less. The two lines through the middle are darker.

A plane at height 0 and the grid lie in the same place and flicker. Put the plane
a little lower, for example at -0.02.

## Sizes that draw nothing

A shape without a picture is not an error. The call returns `true`.

- `draw_cube` with one size of 0 draws a flat sheet that you see from both sides.
- `draw_cube` draws nothing if one or all three sizes are negative. A bar that
  shrinks below 0 disappears.
- `draw_sphere` draws nothing if the radius is 0 or negative, with fewer than 2
  rings or without slices.
- `draw_cylinder` draws nothing with a negative height or with `start` equal to
  `end`. A radius below 0 counts as 0.
- `draw_capsule` draws nothing if the radius is 0 or negative. With `start` equal
  to `end` it is a ball.
- Fewer than 3 sides or slices of a cylinder or a capsule count as 3, and fewer
  than 1 ring of a capsule counts as 1.
- `draw_plane` with one negative side shows its color from below instead of from
  above.
- The calls with `_wires` draw negative sizes too, as a mirrored shape.
- `draw_circle_3d` does not turn the circle if the axis is `.{0, 0, 0}`.

## Errors

Every call returns `ok, error`. After an error nothing is drawn.

| Error | What to do |
| --- | --- |
| `Call begin_mode_3d() before draw_cube().` | Draw between `begin_mode_3d` and `end_mode_3d`. The message names the call. |
| `The positions, sizes and angles of a 3D shape must be finite.` | A number is infinite or not a number, often after a division by 0. |
| `A 3D position must be finite and not too far away to calculate with.` | The shape is too large or too far away. |
| `A 3D shape can have at most 65536 sides, or rings times slices.` | Use fewer. 32 rings and 32 slices already look round. |
| `draw_triangle_strip_3d() needs at least 3 points.` | Pass 3 points or more. |
| `draw_cube() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.` | Use a color with `a = 255`, or Vulkan. |

## Differences from raylib

- raylib shows a cube inside out if one or all three sizes are negative, and also a
  sphere or the ends of a capsule with a negative radius and a cylinder with a
  negative height. Here they draw nothing. A cylinder radius below 0 counts as 0.
- `draw_sphere_wires`, `draw_cylinder_wires` and `draw_capsule_wires` draw every
  edge once. raylib draws some edges twice, for a sphere those at its top and
  bottom. You see this only with a transparent color. A cylinder or capsule with
  a radius of 0 is a single line here too, and all its edges are drawn over each
  other.
- A shape can have at most 65,536 sides, or rings times slices. raylib has no
  limit.
- `draw_circle_3d` turns correctly around very long and very short axes. raylib
  can lose it or change its size.
- `draw_triangle_strip_3d` returns an error with fewer than 3 points. raylib draws
  nothing.
- `draw_circle_3d` with the axis `.{0, 0, 0}` keeps its size. raylib makes it
  smaller by the cosine of the angle.
- The slices of a sphere meet exactly. In raylib small rounding errors add up
  around it.
