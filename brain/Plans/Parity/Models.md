# Models and 3D drawing

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#models) · [Drawing in 3D](../../../modules/mrknlib/3d.md) · [Lighting](../../../modules/mrknlib/lighting.md) · [Signal Ridge sample](../../../examples/external/ridge/README.md)

[What the columns mean](../Parity.md#coverage-rules). Views, meshes, models and materials have raylib's names. Light comes from a shader in the
material, as in raylib. `draw_lit_mesh` stays for Direct3D 12. The [model guide](../../../modules/mrknlib/models.md) lists every difference from raylib. The checks for [meshes](../../../verification/scenarios/meshes-3d.md),
[geometry](../../../verification/scenarios/geometry.md), [lighting](../../../verification/scenarios/lighting.md) and [filtering](../../../verification/scenarios/filtering.md) compare the renderers. The [mesh shader checks](../../../verification/scenarios/mesh-shaders.md) cover shaders in materials.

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

The [model checks](../../../verification/scenarios/models-3d.md) draw the same shape from an OBJ, a GLB and an IQM file and compare the box of the cabin with `(-1.5, -1, -1)` to `(1.5, 1.5, 1)`.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadModel` | `load_model(file_name)` | Both | R6 | OBJ, glTF, GLB and IQM. VOX and M3D follow. |
| `LoadModelFromMesh` | `load_model_from_mesh(mesh)` | Both | R6 | One default material. |
| `IsModelValid` | `is_model_valid(model)` | Both | R6 | Also checks the material numbers. |
| `UnloadModel` | `unload_model(model)` | Both | R6 | Releases the meshes, materials and lists of a model once. The textures stay. |
| `GetModelBoundingBox` | `get_model_bounding_box(model)` | Both | R6 | With `model.transform`, also after a turn. |

## Model views and billboards

The [model checks](../../../verification/scenarios/models-3d.md) compare every pixel with positions worked out by hand: a model turned about each axis, billboards from eight directions and the edges of a box.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawModel` | `draw_model(model, position, scale, tint)` | Both | R6 | Transparency, vertex colors and repeated textures need Vulkan. |
| `DrawModelEx` | `draw_model(model, position, rotation_axis, rotation_angle, scale, tint)` | Both | R6 | The angle is in degrees. |
| `DrawModelWires` | `draw_model_wires(model, position, scale, tint)` | Vulkan | R6 | An error on graphics cards that cannot draw edges. |
| `DrawModelWiresEx` | `draw_model_wires(model, position, rotation_axis, rotation_angle, scale, tint)` | Vulkan | R6 | The same. |
| `DrawBoundingBox` | `draw_bounding_box(box, color)` | Both | R6 | The 12 edges. |
| `DrawBillboard` | `draw_billboard(camera, texture, position, scale, tint)` | Both | R6 | `scale` is the height. Transparent pictures need Vulkan. |
| `DrawBillboardRec` | `draw_billboard(camera, texture, source, position, size, tint)` | Both | R6 | Transparent pictures need Vulkan. |
| `DrawBillboardPro` | `draw_billboard(camera, texture, source, position, up, size, origin, rotation, tint)` | Both | R6 | Transparent pictures need Vulkan. |

## Mesh upload, drawing, and export

Check [instances](../../../verification/scenarios/instances.md) against separate draws with the same transforms. After [mesh release](../../../verification/scenarios/mesh.md), a queued cube must appear and a new draw with its stale handle must fail.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `UploadMesh` | `upload_mesh(*mesh, dynamic)` | Both | R6 | The arrays stay with the program. `create_lit_mesh` makes a mesh for `draw_lit_mesh`. |
| `UpdateMeshBuffer` | `update_mesh_buffer(mesh, index, data, offset)` | Vulkan | R6 | `index` is a `MeshBuffer`. What was drawn before keeps its shape. |
| `UnloadMesh` | `unload_mesh(mesh)` | Both | R6 | Leaves arrays of the program alone. `release_lit_mesh` for a lit mesh. |
| `DrawMesh` | `draw_mesh(mesh, material, transform)` | Both | R6 | Shaders, transparency, vertex colors and repeated textures need Vulkan. `draw_lit_mesh` adds one directional light on both. |
| `DrawMeshInstanced` | `draw_mesh_instanced(mesh, material, transforms, tints, cull)` | Both | R6 | Works without an own shader. `tints` and `cull` are extra. An own shader reads the tint from `instanceTint`. Shaders, transparency, vertex colors and repeated textures need Vulkan. |
| `GetMeshBoundingBox` | `get_mesh_bounding_box(mesh)` | Both | R6 | Reads the vertices in memory, without a matrix. |
| `GenMeshTangents` | `gen_mesh_tangents(*mesh)` | Both | R6 | After `upload_mesh` Vulkan sends them to the graphics card. Direct3D 12 keeps them in memory and cannot change those of the upload. |
| `ExportMesh` | `export_mesh(mesh, file_name)` | Both | R6 | Writes OBJ. Needs the arrays of the mesh. |
| `ExportMeshAsCode` | `export_mesh_as_code(mesh, file_name)` | Both | R6 | Writes Jai. raylib writes a C header. |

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

The [model checks](../../../verification/scenarios/models-3d.md) give one mesh of a model another material. Only this mesh changes its color.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadMaterials` | `load_materials(file_name)` | Both | R6 | Reads MTL files, as raylib does. |
| `LoadMaterialDefault` | `load_material_default()` | Both | R6 | White, without a texture. |
| `IsMaterialValid` | `is_material_valid(material)` | Both | R6 | False after `unload_material` or `unload_shader`. A material without a shader is valid. |
| `UnloadMaterial` | `unload_material(material)` | Both | R6 | Releases its shader and the textures it shows too, as raylib does. |
| `SetMaterialTexture` | `set_material_texture(*material, map_type, texture)` | Both | R6 | Without an own shader only the `.DIFFUSE` map changes the picture. |
| `SetModelMeshMaterial` | `set_model_mesh_material(*model, mesh_id, material_id)` | Both | R6 | Both numbers start at 0. |

## Skeletal animation

Check a single joint that translates from 0 to 2 units. An equal blend of those poses must move its attached vertex 1 unit. An incompatible skeleton must fail validation. The [guide](../../../modules/mrknlib/animation.md#differences-from-raylib) lists every difference from raylib, and the [animation checks](../../../verification/scenarios/animation.md) compare bent, scaled and blended bones with places worked out by hand.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadModelAnimations` | `load_model_animations(file_name)` | Both | R6 | IQM, glTF and GLB. M3D follows. |
| `UpdateModelAnimation` | `update_model_animation(model, anim, frame)` | Vulkan | R6 | Negative frames count back from the end. The processor moves the vertices, or a shader that reads `boneMatrices`. |
| `UpdateModelAnimationEx` | `update_model_animation(model, anim_a, frame_a, anim_b, frame_b, blend)` | Vulkan | R6 | Both animations need the bones of the model. |
| `UnloadModelAnimations` | `unload_model_animations(animations)` | Both | R6 | Takes the whole list. |
| `IsModelAnimationValid` | `is_model_animation_valid(model, anim)` | Both | R6 | Compares the number of bones, as raylib does. Also false for an unloaded model or animation. |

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
