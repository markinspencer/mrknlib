# Models and 3D drawing

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#models) · [Current 3D contract](../../../modules/mrknlib/README.md#3d-camera) · [3D comparison](../../../verification/scenarios/geometry.md)

Vulkan supports optional mesh textures and directional lighting. The
[lighting checks](../../../verification/scenarios/lighting.md) cover normals,
transforms and drawing the same geometry without lighting. Direct3D 12
lighting and smooth mesh sampling are tracked in [R2b](../Release-2b.md).
The [filtering checks](../../../verification/scenarios/filtering.md) verify
per-draw nearest, linear and trilinear sampling on Vulkan for textured,
lit, grouped and culled meshes. R6 reviews each mapping.
The [external Signal Ridge guide](../../../examples/external/ridge/README.md)
uses these Vulkan paths together and works through a reflected mesh conversion.

## Shapes in a 3D view

Check a triangle strip against the same two triangles drawn separately. Both faces must remain visible with consistent winding. The [camera checks](../../../verification/scenarios/camera3.md) cover depth and clipping.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawLine3D` | Missing | R6 | Draw a colored segment between world coordinates. |
| `DrawPoint3D` | Missing | R6 | Mark a single world position in the view. |
| `DrawCircle3D` | Missing | R6 | Orient a circle with a rotation axis and angle. |
| `DrawTriangle3D` | Partial | R6 | `draw_triangle_3d` fills a counterclockwise triangle but requires opaque color. |
| `DrawTriangleStrip3D` | Partial | R6 | A caller can split the strip into opaque `draw_triangle_3d` calls, alternating the vertex order. |
| `DrawCube` | Missing | R6 | Draw a solid box with independent width, height, and depth. |
| `DrawCubeV` | Missing | R6 | Size a solid box with one vector. |
| `DrawCubeWires` | Missing | R6 | Outline a box given three dimensions. |
| `DrawCubeWiresV` | Missing | R6 | Outline a box given a size vector. |
| `DrawSphere` | Missing | R6 | Draw a solid sphere from its center and radius. |
| `DrawSphereEx` | Missing | R6 | Let the caller choose ring and slice counts for a sphere. |
| `DrawSphereWires` | Missing | R6 | Show the wireframe of a sphere at the requested resolution. |
| `DrawCylinder` | Missing | R6 | Draw a cylinder or cone with two radii, a height, and a side count. |
| `DrawCylinderEx` | Missing | R6 | Orient a solid cylinder between endpoints with separate radii. |
| `DrawCylinderWires` | Missing | R6 | Draw a wireframe cylinder with a given height and end radii. |
| `DrawCylinderWiresEx` | Missing | R6 | Align a wireframe cylinder with the line between its endpoints. |
| `DrawCapsule` | Missing | R6 | Draw a solid capsule between the two cap centers. |
| `DrawCapsuleWires` | Missing | R6 | Draw the capsule wireframe with the requested rings and slices. |
| `DrawPlane` | Missing | R6 | Center a rectangle of the given dimensions in a plane parallel to XZ. |
| `DrawRay` | Missing | R6 | Show a ray starting at its origin and following its direction. |
| `DrawGrid` | Missing | R6 | Center a grid at the origin with a chosen division count and spacing. |

## Model loading and ownership

Check the [cabin fixture](../../../verification/scenarios/model.md) against its authored bounds of `(-1.5, -1, -1)` to `(1.5, 1.5, 1)`. A bad face must leave no partial model.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadModel` | Partial | R6 | `load_obj` reads triangulated OBJ data with UVs. Callers must upload the mesh and supply its texture. |
| `LoadModelFromMesh` | Missing | R6 | Create a model around an existing mesh with a default material. |
| `IsModelValid` | Missing | R6 | Report whether the model has the resources required to draw its meshes. |
| `UnloadModel` | Partial | R6 | `release_model` frees CPU arrays. The caller must also call `release_mesh` for each upload. |
| `GetModelBoundingBox` | Partial | R6 | `load_obj` supplies local `min` and `max` for one mesh. Models with several meshes need combined bounds. |

## Model views and billboards

Check a billboard with distinct corner colors from two camera angles. It must face the camera and preserve the selected texture region. A front view of a wireframe box must leave its center clear.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawModel` | Partial | R6 | `draw_mesh` handles one upload with a supplied texture, transform, and opaque tint. |
| `DrawModelEx` | Partial | R6 | `draw_mesh` accepts a `Transform3`. Callers compose rotation and scale and draw each mesh. |
| `DrawModelWires` | Missing | R6 | Show the edges of a translated, uniformly scaled model. |
| `DrawModelWiresEx` | Missing | R6 | Apply axis rotation and separate scale factors to a model wireframe. |
| `DrawBoundingBox` | Missing | R6 | Outline the box between the minimum and maximum corners. |
| `DrawBillboard` | Missing | R6 | Draw a tinted texture facing the camera at a world position. |
| `DrawBillboardRec` | Missing | R6 | Place a selected texture region on a billboard with a given width and height. |
| `DrawBillboardPro` | Missing | R6 | Control billboard orientation, pivot, and rotation for a texture region. |

## Mesh upload, drawing, and export

Check [instances](../../../verification/scenarios/instances.md) against separate draws with the same transforms. After [mesh release](../../../verification/scenarios/mesh.md), a queued cube must appear and a new draw with its stale handle must fail.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `UploadMesh` | Partial | R6 | `create_mesh` uploads immutable indexed positions and UVs. Vulkan also supports `create_lit_mesh` with caller-supplied normals. |
| `UpdateMeshBuffer` | Missing | R6 | Replace a byte range in a selected mesh buffer. |
| `UnloadMesh` | Mapped | R6 | `release_mesh` and `release_lit_mesh` retire uploaded meshes. The caller owns the input arrays. |
| `DrawMesh` | Partial | R6 | `draw_mesh` supports opaque tint, an optional texture on Vulkan and an explicit texture on Direct3D 12. `draw_lit_mesh` adds a world-space directional light on Vulkan. Material maps and shader selection remain open. |
| `DrawMeshInstanced` | Partial | R6 | `draw_mesh_instances` accepts per-copy tint and transform. Copies share one texture when supplied. Vulkan can draw the group without a texture argument. The lit variants share one light and use the same per-copy data. General materials remain open. |
| `GetMeshBoundingBox` | Missing | R6 | Return local bounds for arbitrary mesh geometry, including caller uploads. |
| `GenMeshTangents` | Missing | R6 | Derive tangent vectors from vertex positions, normals, and UVs. |
| `ExportMesh` | Missing | R6 | Save mesh geometry to a file and report whether the write succeeded. |
| `ExportMeshAsCode` | Missing | R6 | Emit the mesh attributes as arrays in a C header. |

## Generated meshes

Check a box of size `(2, 4, 6)` centered at the origin. Its corners must reach `(±1, ±2, ±3)`. The underside of a hemisphere must have no cap.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GenMeshPoly` | Missing | R6 | Build a regular polygon given its radius and side count. |
| `GenMeshPlane` | Missing | R6 | Subdivide a rectangular plane independently along X and Z. |
| `GenMeshCube` | Missing | R6 | Build a box mesh with three independent dimensions. |
| `GenMeshSphere` | Missing | R6 | Build a sphere mesh with the chosen radius, rings, and slices. |
| `GenMeshHemiSphere` | Missing | R6 | Build an open hemisphere with a configurable resolution. |
| `GenMeshCylinder` | Missing | R6 | Build a cylindrical mesh given its radius, height, and slice count. |
| `GenMeshCone` | Missing | R6 | Build a cone with a selectable number of sides. |
| `GenMeshTorus` | Missing | R6 | Build a torus with separate controls for ring and tube resolution. |
| `GenMeshKnot` | Missing | R6 | Build a tube along a trefoil knot with configurable size and resolution. |
| `GenMeshHeightmap` | Missing | R6 | Convert image values to terrain elevations within the requested dimensions. |
| `GenMeshCubicmap` | Missing | R6 | Convert image cells to block geometry at the requested cube size. |

## Materials

Check two meshes with different solid textures. Reassigning the second mesh to the first material must change only the second mesh's color.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadMaterials` | Missing | R6 | Read the material list and its count from a file. |
| `LoadMaterialDefault` | Missing | R6 | Supply a ready material with default shader and texture settings. |
| `IsMaterialValid` | Missing | R6 | Check the shader and textures a material needs. |
| `UnloadMaterial` | Missing | R6 | Release the resources the material owns. |
| `SetMaterialTexture` | Missing | R6 | Assign a texture to a specific material map. |
| `SetModelMeshMaterial` | Missing | R6 | Select a model material for an individual mesh. |

## Skeletal animation

Check a single joint that translates from 0 to 2 units. An equal blend of those poses must move its attached vertex 1 unit. An incompatible skeleton must fail validation.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadModelAnimations` | Missing | R6 | Read animation clips and their count from a model file. |
| `UpdateModelAnimation` | Missing | R6 | Pose the skeleton and deform the mesh at a given frame. |
| `UpdateModelAnimationEx` | Missing | R6 | Blend poses from two clips at independently selected frames. |
| `UnloadModelAnimations` | Missing | R6 | Release all clips and their pose data. |
| `IsModelAnimationValid` | Missing | R6 | Compare a clip's skeleton with the model's bone hierarchy. |

## Overlap and ray hits

Check a unit sphere at the origin. A ray from `(0, 0, 3)` along negative Z must hit `(0, 0, 1)` at distance 2 with normal `(0, 0, 1)`. A parallel ray at X = 2 must miss.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `CheckCollisionSpheres` | Missing | R6 | Test overlap using the two center positions and radii. |
| `CheckCollisionBoxes` | Missing | R6 | Test overlap of two axis-aligned boxes. |
| `CheckCollisionBoxSphere` | Missing | R6 | Test a sphere against an axis-aligned box. |
| `GetRayCollisionSphere` | Missing | R6 | Return the distance, point, and normal of a sphere hit. |
| `GetRayCollisionBox` | Missing | R6 | Report the ray's intersection with a box and the face normal. |
| `GetRayCollisionMesh` | Missing | R6 | Find the nearest ray hit on a transformed mesh. |
| `GetRayCollisionTriangle` | Missing | R6 | Report a ray hit within the three edges of a triangle. |
| `GetRayCollisionQuad` | Missing | R6 | Report a ray hit on a face defined by four corners. |
