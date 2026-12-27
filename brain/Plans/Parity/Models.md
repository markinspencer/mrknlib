# Models and 3D drawing

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#models) · [Drawing in 3D](../../../modules/mrknlib/3d.md) · [Lighting](../../../modules/mrknlib/lighting.md) · [Signal Ridge sample](../../../examples/external/ridge/README.md)

[What the columns mean](../Parity.md#coverage-rules). Views, meshes and materials have raylib's names. `load_obj` and the light keep their own calls until
models and shaders follow. The checks for [meshes](../../../verification/scenarios/meshes-3d.md),
[geometry](../../../verification/scenarios/geometry.md), [lighting](../../../verification/scenarios/lighting.md) and [filtering](../../../verification/scenarios/filtering.md) compare the renderers.

## Shapes in a 3D view

The [guide](../../../modules/mrknlib/shapes-3d.md) lists every difference from raylib. The [3D shapes checks](../../../verification/scenarios/shapes-3d.md) compare each shape with its geometry from all sides. The [camera checks](../../../verification/scenarios/camera3.md) cover depth and clipping. A transparent color needs Vulkan.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawLine3D` | `draw_line_3d(start, end, color)` | Both | R6 | Transparent colors need Vulkan. |
| `DrawPoint3D` | `draw_point_3d(position, color)` | Both | R6 | A line of length 0.1 along Z. |
| `DrawCircle3D` | `draw_circle_3d(center, radius, rotation_axis, rotation_angle, color)` | Both | R6 | The angle is in degrees. |
| `DrawTriangle3D` | `draw_triangle_3d(v1, v2, v3, color)` | Both | R6 | Transparent colors need Vulkan. |
| `DrawTriangleStrip3D` | `draw_triangle_strip_3d(points, color)` | Both | R6 | Fewer than 3 points are an error. |
| `DrawCube` | `draw_cube(position, width, height, length, color)` | Both | R6 | Draws nothing where raylib shows the cube inside out. |
| `DrawCubeV` | `draw_cube(position, size, color)` | Both | R6 | Same name as with three sizes. |
| `DrawCubeWires` | `draw_cube_wires(position, width, height, length, color)` | Both | R6 | The 12 edges. |
| `DrawCubeWiresV` | `draw_cube_wires(position, size, color)` | Both | R6 | Same name as with three sizes. |
| `DrawSphere` | `draw_sphere(center, radius, color)` | Both | R6 | 16 rings and 16 slices. |
| `DrawSphereEx` | `draw_sphere(center, radius, rings, slices, color)` | Both | R6 | At most 65536 rings times slices. |
| `DrawSphereWires` | `draw_sphere_wires(center, radius, rings, slices, color)` | Both | R6 | The edges of all triangles. |
| `DrawCylinder` | `draw_cylinder(position, radius_top, radius_bottom, height, sides, color)` | Both | R6 | `position` is the middle of the base. |
| `DrawCylinderEx` | `draw_cylinder(start, end, start_radius, end_radius, sides, color)` | Both | R6 | Same name as the upright cylinder. |
| `DrawCylinderWires` | `draw_cylinder_wires(position, radius_top, radius_bottom, height, sides, color)` | Both | R6 | Draws each line once. |
| `DrawCylinderWiresEx` | `draw_cylinder_wires(start, end, start_radius, end_radius, sides, color)` | Both | R6 | Draws each line once. |
| `DrawCapsule` | `draw_capsule(start, end, radius, rings, slices, color)` | Both | R6 | `rings` counts for each round end. |
| `DrawCapsuleWires` | `draw_capsule_wires(start, end, radius, rings, slices, color)` | Both | R6 | Draws each line once. |
| `DrawPlane` | `draw_plane(center, size, color)` | Both | R6 | Visible from above. |
| `DrawRay` | `draw_ray(ray, color)` | Both | R6 | 10,000 times as long as the direction. |
| `DrawGrid` | `draw_grid(slices, spacing)` | Both | R6 | An odd number draws one cell less. |

## Model loading and ownership

Check the [cabin fixture](../../../verification/scenarios/model.md) against its authored bounds of `(-1.5, -1, -1)` to `(1.5, 1.5, 1)`. A bad face must leave no partial model.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadModel` | `load_obj(path)` | Both | R6 | OBJ files with triangles and texture coordinates. Upload its `mesh` with `upload_mesh`. The name changes with the 3D interface. |
| `LoadModelFromMesh` | `load_model_from_mesh(mesh)` | Both | R6 | One default material. Draw its parts with `draw_mesh` until `draw_model` exists. |
| `IsModelValid` | | Later | R6 | Report whether the model has the resources required to draw its meshes. |
| `UnloadModel` | `unload_model(model)` | Both | R6 | Releases the meshes, materials and lists of a model once. `release_model(*model)` frees the arrays of `load_obj`. |
| `GetModelBoundingBox` | | Later | R6 | `load_obj` gives the corners as `min` and `max` of the model. |

## Model views and billboards

Check a billboard with distinct corner colors from two camera angles. It must face the camera and preserve the selected texture region. A front view of a wireframe box must leave its center clear.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawModel` | | Later | R6 | Until then upload the mesh of `load_obj` and draw it with `draw_mesh`. |
| `DrawModelEx` | | Later | R6 | Until then `draw_mesh` takes the rotation and the scale as a `Matrix`. |
| `DrawModelWires` | | Later | R6 | Show the edges of a translated, uniformly scaled model. |
| `DrawModelWiresEx` | | Later | R6 | Apply axis rotation and separate scale factors to a model wireframe. |
| `DrawBoundingBox` | | Later | R6 | Outline the box between the minimum and maximum corners. |
| `DrawBillboard` | | Later | R6 | Draw a tinted texture facing the camera at a world position. |
| `DrawBillboardRec` | | Later | R6 | Place a selected texture region on a billboard with a given width and height. |
| `DrawBillboardPro` | | Later | R6 | Control billboard orientation, pivot, and rotation for a texture region. |

## Mesh upload, drawing, and export

Check [instances](../../../verification/scenarios/instances.md) against separate draws with the same transforms. After [mesh release](../../../verification/scenarios/mesh.md), a queued cube must appear and a new draw with its stale handle must fail.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `UploadMesh` | `upload_mesh(*mesh, dynamic)` | Both | R6 | The arrays stay with the program. `create_lit_mesh` makes a mesh for `draw_lit_mesh`. |
| `UpdateMeshBuffer` | `update_mesh_buffer(mesh, index, data, offset)` | Vulkan | R6 | `index` is a `MeshBuffer`. What was drawn before keeps its shape. |
| `UnloadMesh` | `unload_mesh(mesh)` | Both | R6 | Leaves arrays of the program alone. `release_lit_mesh` for a lit mesh. |
| `DrawMesh` | `draw_mesh(mesh, material, transform)` | Both | R6 | Transparency, vertex colors and repeated textures need Vulkan. `draw_lit_mesh` adds one directional light. |
| `DrawMeshInstanced` | `draw_mesh_instanced(mesh, material, transforms, tints, cull)` | Both | R6 | Works without an own shader. `tints` and `cull` are extra. Transparency, vertex colors and repeated textures need Vulkan. |
| `GetMeshBoundingBox` | `get_mesh_bounding_box(mesh)` | Both | R6 | Reads the vertices in memory, without a matrix. |
| `GenMeshTangents` | `gen_mesh_tangents(mesh)` | Both | R6 | For a mesh that is uploaded without tangents they stay in memory. New ones for a mesh uploaded with tangents need Vulkan. |
| `ExportMesh` | | Later | R6 | Save mesh geometry to a file and report whether the write succeeded. |
| `ExportMeshAsCode` | | Later | R6 | Emit the mesh attributes as arrays in a C header. |

## Generated meshes

Check a box of size `(2, 4, 6)` centered at the origin. Its corners must reach `(±1, ±2, ±3)`. The underside of a hemisphere must have no cap. The [guide](../../../modules/mrknlib/generated-meshes.md#differences-from-raylib) lists every difference from raylib, and the [mesh generator checks](../../../verification/scenarios/mesh-generators.md) compare both.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GenMeshPoly` | `gen_mesh_poly(sides, radius)` | Both | R6 | Flat, faces up. |
| `GenMeshPlane` | `gen_mesh_plane(width, length, res_x, res_z)` | Both | R6 | Can have more than 65,536 corners. |
| `GenMeshCube` | `gen_mesh_cube(width, height, length)` | Both | R6 | 24 corners with indices. |
| `GenMeshSphere` | `gen_mesh_sphere(radius, rings, slices)` | Both | R6 | Poles on the Z axis. |
| `GenMeshHemiSphere` | `gen_mesh_hemi_sphere(radius, rings, slices)` | Both | R6 | Open below. |
| `GenMeshCylinder` | `gen_mesh_cylinder(radius, height, slices)` | Both | R6 | Stands on the origin, closed. |
| `GenMeshCone` | `gen_mesh_cone(radius, height, slices)` | Both | R6 | Stands on the origin, closed. |
| `GenMeshTorus` | `gen_mesh_torus(radius, size, rad_seg, sides)` | Both | R6 | `radius` from 0.1 to 1, in parts of half the size. |
| `GenMeshKnot` | `gen_mesh_knot(radius, size, rad_seg, sides)` | Both | R6 | `radius` from 0.5 to 3, in tenths of the size. |
| `GenMeshHeightmap` | `gen_mesh_heightmap(heightmap, size)` | Both | R6 | Height is the mean of red, green and blue. |
| `GenMeshCubicmap` | `gen_mesh_cubicmap(cubicmap, cube_size)` | Both | R6 | White is a block, black a room. |

## Materials

Check two meshes with different solid textures. Reassigning the second mesh to the first material must change only the second mesh's color.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadMaterials` | | Later | R6 | Read the material list and its count from a file. |
| `LoadMaterialDefault` | `load_material_default()` | Both | R6 | White, without a texture. |
| `IsMaterialValid` | `is_material_valid(material)` | Both | R6 | False after `unload_material`. |
| `UnloadMaterial` | `unload_material(material)` | Both | R6 | Releases the textures it shows too, as raylib does. |
| `SetMaterialTexture` | `set_material_texture(*material, map_type, texture)` | Both | R6 | Only the `.DIFFUSE` map changes the picture so far. |
| `SetModelMeshMaterial` | | Later | R6 | Select a model material for an individual mesh. |

## Skeletal animation

Check a single joint that translates from 0 to 2 units. An equal blend of those poses must move its attached vertex 1 unit. An incompatible skeleton must fail validation.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadModelAnimations` | | Later | R6 | Read animation clips and their count from a model file. |
| `UpdateModelAnimation` | | Later | R6 | Pose the skeleton and deform the mesh at a given frame. |
| `UpdateModelAnimationEx` | | Later | R6 | Blend poses from two clips at independently selected frames. |
| `UnloadModelAnimations` | | Later | R6 | `unload_model_animations(animations)` exists, but nothing loads a list for it yet. |
| `IsModelAnimationValid` | | Later | R6 | Compare a clip's skeleton with the model's bone hierarchy. |

## Overlap and ray hits

Check a unit sphere at the origin. A ray from `(0, 0, 3)` along negative Z must hit `(0, 0, 1)` at distance 2 with normal `(0, 0, 1)`. A parallel ray at X = 2 must miss. The [guide](../../../modules/mrknlib/collisions.md#differences-from-raylib-in-3d) lists every difference from raylib, and the [3D collision checks](../../../verification/scenarios/collisions-3d.md) compare both.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `CheckCollisionSpheres` | `check_collision_spheres(center1, radius1, center2, radius2)` | Both | R6 | Spheres that touch collide. |
| `CheckCollisionBoxes` | `check_collision_boxes(box1, box2)` | Both | R6 | A common side, edge or corner is enough. |
| `CheckCollisionBoxSphere` | `check_collision_box_sphere(box, center, radius)` | Both | R6 | Measures to the nearest point of the box. |
| `GetRayCollisionSphere` | `get_ray_collision_sphere(ray, center, radius)` | Both | R6 | The direction can have any length. |
| `GetRayCollisionBox` | `get_ray_collision_box(ray, box)` | Both | R6 | A ray that leaves the surface does not hit. |
| `GetRayCollisionMesh` | `get_ray_collision_mesh(ray, mesh, transform)` | Both | R6 | The nearest triangle from either side. Reads the arrays in memory. |
| `GetRayCollisionTriangle` | `get_ray_collision_triangle(ray, p1, p2, p3)` | Both | R6 | Hits from both sides. |
| `GetRayCollisionQuad` | `get_ray_collision_quad(ray, p1, p2, p3, p4)` | Both | R6 | The nearer half counts. |
