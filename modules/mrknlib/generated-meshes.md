# Generated meshes

These calls build a mesh from a few numbers or from an image. It is on the graphics
card right away, ready for [`draw_mesh`](3d.md).

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "Generated meshes");
    defer close_window();
    set_target_fps(60);

    heights := gen_image_perlin_noise(48, 48, 0, 0, 3);
    ground := gen_mesh_heightmap(heights, .{20, 4, 20});
    ball := gen_mesh_sphere(0.5, 16, 32);
    squares := gen_image_checked(64, 64, 4, 4, DARKGREEN, LIME);
    material := load_material_default();
    set_material_texture(*material, .DIFFUSE, load_texture_from_image(squares));
    white := load_material_default();
    unload_image(heights);
    unload_image(squares);

    camera := Camera3D.{position = .{0, 14, 16}, target = .{0, 0, 0}, up = .{0, 1, 0}, fovy = 45};
    middle := matrix_translate(-10, 0, -10);
    while !window_should_close() {
        ray := get_screen_to_world_ray(get_mouse_position(), camera);
        collision := get_ray_collision_mesh(ray, ground, middle);

        begin_drawing();
        clear_background(SKYBLUE);
        begin_mode_3d(camera);
        draw_mesh(ground, material, middle);
        if collision.hit draw_mesh(ball, white, matrix_translate(collision.point.x, collision.point.y, collision.point.z));
        end_mode_3d();
        end_drawing();
        reset_temporary_storage();
    }
}
```

This shows hills with a white ball that follows the mouse.
[`get_ray_collision_mesh`](collisions.md#rays-at-a-mesh) finds the place under the mouse.

## Calls

Every `gen_mesh_*` call returns `Mesh, string`. Sizes are `float32`, numbers of
parts `int`.

| Call | Mesh |
| --- | --- |
| `gen_mesh_poly(sides, radius)` | Flat polygon around the origin. It faces up. |
| `gen_mesh_plane(width, length, res_x, res_z)` | Flat rectangle around the origin, `width` along X and `length` along Z, divided into `res_x` by `res_z` parts. It faces up. |
| `gen_mesh_cube(width, height, length)` | Box around the origin, along X, Y and Z |
| `gen_mesh_sphere(radius, rings, slices)` | Sphere around the origin. Its poles are on the Z axis. |
| `gen_mesh_hemi_sphere(radius, rings, slices)` | Upper half of a sphere, from Y = 0. It is open below. |
| `gen_mesh_cylinder(radius, height, slices)` | Cylinder from Y = 0 up to `height`, closed at both ends |
| `gen_mesh_cone(radius, height, slices)` | Cone from Y = 0 up to its tip at `height`, closed below |
| `gen_mesh_torus(radius, size, rad_seg, sides)` | Ring around the Z axis. `size` is the diameter of the circle in the middle of the tube. The tube has the radius `radius * size / 2`. |
| `gen_mesh_knot(radius, size, rad_seg, sides)` | Tube in the shape of a trefoil knot around the Z axis. The tube has the radius `radius * size / 10`. |
| `gen_mesh_heightmap(heightmap: Image, size: Vector3)` | [Ground](#ground-from-an-image) from the brightness of an image |
| `gen_mesh_cubicmap(cubicmap: Image, cube_size: Vector3)` | [Walls and rooms](#walls-from-an-image) from the colors of an image |
| `gen_mesh_tangents(mesh: *Mesh) -> bool, string` | Calculates [tangents](#tangents) for a mesh you have |

For a ring and a knot, `rad_seg` counts the parts around the tube and `sides` the
parts along it. `radius` stays between 0.1 and 1 for a ring and between 0.5 and 3
for a knot. Other values count as the nearest one of these.

To put a mesh somewhere else, give `draw_mesh` a matrix. A cube has its middle at the
origin, but a cylinder and a cone stand on it.

### Texture, normals and size

- All texture coordinates lie between 0 and 1. The polygon has (0, 0) everywhere,
  so it shows one color of a texture. So do the ends of cylinders and cones.
- Normals have length 1 and point to the visible side. Curved surfaces have smooth
  normals. A shader with [light](lighting.md) uses them.
- Very coarse rings and knots are an exception, as in raylib. Some normals of
  `gen_mesh_knot(1, 2, 3, 3)` point to the other side. With more parts, as in
  `gen_mesh_knot(1, 2, 8, 16)`, all are right.
- A size of 0 gives a flat mesh. A negative size mirrors the mesh, which turns some
  shapes inside out. The hemisphere takes a negative radius as 0.

A finer mesh looks rounder and takes more memory:

| Mesh | Triangles |
| --- | --- |
| Polygon | `sides` |
| Plane, sphere, hemisphere, ring, knot | 2 for each part, so `2 * rings * slices` for a sphere |
| Cube | 12 |
| Cylinder, cone | `18 * slices`, `17 * slices` |
| Height map | `2 * (width - 1) * (height - 1)` |

A cube and a plane share their corners through `indices`. The others have three
vertices of their own for each triangle.

## Ground from an image

The first pixel is at the origin and the last one at `size.x` and `size.z`. Black is
at height 0, white at `size.y`. The red, green and blue of a pixel count alike.
Each square of four pixels becomes two triangles, with normals that show their edges.
The texture covers the whole ground once.

## Walls from an image

Each pixel is a cell of `cube_size`. The first one has its middle at the origin, the
next one follows along X. The floor is at Y = 0, the ceiling at `cube_size.y`.

| Pixel | Cell |
| --- | --- |
| White, (255, 255, 255, 255) | Solid block with a top and a bottom. It has a wall towards every black pixel and at the rim of the image. |
| Black, (0, 0, 0, 255) | Room with a floor and a ceiling. You see them from inside. |
| Any other color | Empty. The blocks beside it have no wall there. |

Divide your texture into four squares:

| | Left | Right |
| --- | --- | --- |
| Upper | Walls towards +X and +Z | Walls towards -X and -Z |
| Lower | Tops of blocks and ceilings | Bottoms of blocks and floors |

## Tangents

Shaders with normal maps need tangents. The mesh has to have `vertices`, `normals`
and `texcoords`. Four numbers for each vertex go into `mesh.tangents`. The first three
are the direction in which the texture runs to the right, the last one is 1 or -1 for the
side of the other direction.

Give a mesh of your own an array for them before the upload:

```jai
mesh.tangents = NewArray(4 * mesh.vertex_count, float32);
defer free(mesh.tangents.data);
ok, error := gen_mesh_tangents(*mesh);
if ok upload_mesh(*mesh, dynamic = false);
```

- Before the upload the call needs no window, but it needs your array. It fills the
  array, and `upload_mesh` sends the tangents to the graphics card.
- After the upload, and for every mesh from a `gen_mesh_*` call, you need no array. If
  there is none, the library makes one.
- If `mesh.tangents` already has an array, the call writes into it.
- After the upload the graphics card gets the tangents too, also if the mesh had none
  in `upload_mesh`. What you have already drawn in this frame stays as it is.
- On Direct3D 12 only `mesh.tangents` changes, and only if the mesh had none in `upload_mesh`.
- If the call returns `false`, nothing has changed, neither your array nor the graphics
  card.

## Who frees what

- `unload_mesh(mesh)` releases a generated mesh and all its arrays. `close_window()` releases
  those that are left. Do not free the arrays yourself, and do not read them afterwards.
- [`load_model_from_mesh`](3d.md) takes the mesh over. Then call only `unload_model`.
- The image stays yours. You can unload it right after the call.
- An array that you put into `mesh.tangents` stays yours. `unload_mesh` releases the one
  that `gen_mesh_tangents` made.

## Errors

If a `gen_mesh_*` call that makes a mesh fails, the mesh is empty and nothing has to be
released. If `gen_mesh_tangents` fails, your mesh stays as it was.

| Error | Reason |
| --- | --- |
| `Call init_window() before gen_mesh_cube().` | The window is not open. The other calls name themselves. |
| `gen_mesh_sphere() needs at least 3 rings and 3 slices.` | Too few parts. Every round shape needs at least 3 of each, a plane 1. |
| `The sizes for gen_mesh_cube() must be finite.` | A size is NaN, infinity or minus infinity |
| `gen_mesh_heightmap() needs an image of at least 2 by 2 pixels.` | One pixel has no surface |
| `gen_mesh_cubicmap() needs an image with at least one white or black pixel.` | The mesh would be empty |
| `A generated mesh can have at most 16,777,216 corners. Ask for fewer parts.` | Corners are the vertices of the mesh. This is the limit of `upload_mesh`. |
| `gen_mesh_tangents() needs vertices, texture coordinates and normals for each vertex of Mesh.vertex_count.` | An array is missing or has another length |
| `Mesh.tangents needs 4 numbers for each vertex of Mesh.vertex_count.` | The array in `mesh.tangents` has another length |
| `Before upload_mesh(), put an array with 4 numbers for each vertex into Mesh.tangents. gen_mesh_tangents() fills it.` | The mesh is not uploaded and `mesh.tangents` is empty |
| `Mesh.vertex_count has changed since the upload.` | Set it back to the number of `upload_mesh` |
| `gen_mesh_tangents() on a mesh that was uploaded with tangents needs the Vulkan renderer. ...` | Direct3D 12 cannot change an uploaded mesh |
| `Mesh.triangle_count is larger than the arrays of the mesh.` | There are fewer corners than the count says |
| `A mesh index points past the last vertex.` | A value in `indices` is too large |
| `This mesh is already unloaded.` | `gen_mesh_tangents` got a mesh after its `unload_mesh` |

An image that cannot be read gives the error of `load_image_colors`.

## Differences from raylib

Number and order of the vertices, positions, normals and texture coordinates are those of
raylib 6.2, except here:

| Input | raylib 6.2 | Here |
| --- | --- | --- |
| Fewer than 3 parts, a plane with 0 parts, an image with one row | An empty or broken mesh | Error |
| NaN or infinite size | A mesh with such positions. A hemisphere takes minus infinity as 0. | Error |
| More than 65,535 corners | Indices have 16 bits. A finer plane connects wrong corners, and `GenMeshSphere(1, 300, 300)` ends the program. | Works up to 16,777,216 corners |
| Negative size | Normals stay those of the positive size | Normals point to the visible side |
| Ring with `radius` 1 or more | The corners in the middle point share one normal | Each side keeps its own |
| Seams and poles of round shapes | Neighbors can differ in the last digit | They are equal, so there is no gap |
| Hemisphere before the first sphere of the program | Has `6 * slices` corners less, because the triangles without area at the poles are missing | Always the same mesh |
| Tangents of triangles with a very small part of the texture | Left out | Count. Only triangles without any area in the texture are left out. |
| Tangents of very small triangles, such as those of `gen_mesh_plane(0.00001, 0.00002, 1, 1)` | Do not follow the texture. This plane has (-1, 0, 0, 1). | Follow the texture at any size. This plane has (1, 0, 0, -1). |
| Fourth number of a tangent where the normal lies in the plane of its triangle, as at three corners of `gen_mesh_cylinder(1, 5, 3)` | 1 or -1, as rounding decides | Can have the other sign |
| Tangent where the texture has no direction | Can lean out of the surface | Lies in the surface |
| Tangents for a mesh that is already uploaded without them | Go to the graphics card | The same on Vulkan. On Direct3D 12 they stay in `mesh.tangents`. |
| Tangents for a mesh that already has an array | Frees the array and makes a new one | Writes into the array. If it is yours, it stays yours. |
| Tangents before the upload without an array | Makes one | Error |
| Tangents after `unload_mesh` | Reads memory that is already free | Error |

See the [scenario](../../verification/scenarios/mesh-generators.md) for the checks.
