# The interface for 3D programs

[Release 6 plan](Release-6.md) · [Interface for 2D programs](API-2D.md) · [Feature tracker](Parity.md) · [Roadmap](Roadmap.md#the-path-for-3d)

**3D follows the same rules as 2D: a Jai version of raylib's interface.** [raylib 6.2](Parity.md#reference-versions) decides names, parameters, their
order, units, defaults and behavior. The maintainer accepted this list on 2026-12-26. The rules of the
[2D interface](API-2D.md) for names and for Jai hold here too.

**`main` does not have these calls yet.** They are built on the preview branch, except where a mark says otherwise. Their signatures below are copied from that code.
[Release 6](Release-6.md#from-the-preview-to-main) says what has to happen before they reach `main`. Until then the [module guides](../../modules/mrknlib/README.md)
describe the calls that `main` has. The guides for 3D come with the calls. This note names them without a link.

| Mark | Meaning |
| --- | --- |
| No mark | Built on the preview branch |
| **Not ready** | The call exists on the preview branch and returns an error that says so. The signature stays. |

## Rules for 3D

1. **3D draws only between `begin_mode_3d` and `end_mode_3d`.** One view is open at a time. It starts in an open frame or render texture, and not inside
   `begin_mode_2d`. Inside a view, 2D shapes, textures, text, `clear_background` and `begin_texture_mode` return `false`. raylib accepts them there.
   Clipping and blending work around a view and inside it.
2. **Directions.** X points right, Y up, and Z toward the viewer when the camera looks along -Z. The world is right-handed. Triangles are visible from the
   side where their corners go counterclockwise. Lines are visible from everywhere.
3. **Depth.** Between solid things the nearer one covers the farther one, in any order of the calls. At the same distance the later drawing wins.
   A transparent surface hides what is drawn behind it later. Draw solid things first, then transparent ones from far to near.
   Depth stays from one view to the next in a frame. `clear_background` clears it together with the picture, inside a clip only in that part.
   Clear it between views with another `projection` or other clip planes, because their depths do not compare. `3d.md` shows how.
4. **Units.** Angles are degrees in drawing calls, in `fovy` and in `update_camera` with movements. They are radians in matrices, quaternions and the
   camera steps such as `camera_yaw`. With `.ORTHOGRAPHIC`, `fovy` is the height of the view in units of the world.
5. **Counts and indexes** are `int`, which is `s64`. Pixel sizes and shader locations are `s32`. A frame of an animation is a `float32`.
6. **Parameters** keep raylib's order. A pointer with a count is a slice. The rectangle of a billboard is called `source`, as in `draw_texture`.
7. **Vulkan first.** The calls exist on both renderers. [Direct3D 12](#direct3d-12) returns the common error for what it cannot do yet.

## Types

```jai
Matrix :: Math.Matrix4;
CameraProjection :: enum s32 { PERSPECTIVE; ORTHOGRAPHIC; }
Camera3D :: struct { position: Vector3; target: Vector3; up: Vector3 = .{0, 1, 0}; fovy: float32 = 45; projection: CameraProjection = .PERSPECTIVE; }
Camera :: Camera3D;
CameraMode :: enum s32 { CUSTOM; FREE; ORBITAL; FIRST_PERSON; THIRD_PERSON; }
Ray :: struct { position: Vector3; direction: Vector3; }
RayCollision :: struct { hit: bool; distance: float32; point: Vector3; normal: Vector3; }
BoundingBox :: struct { min: Vector3; max: Vector3; }
```

```jai
Mesh :: struct {
    vertex_count: s64; triangle_count: s64; vertices: [] float32; texcoords: [] float32; texcoords2: [] float32; normals: [] float32;
    tangents: [] float32; colors: [] u8; indices: [] u32; bone_count: s64; bone_indices: [] u8; bone_weights: [] float32;
    anim_vertices: [] float32; anim_normals: [] float32; id: u64;
}
MeshBuffer :: enum s32 { POSITION; TEXCOORD; NORMAL; COLOR; TANGENT; TEXCOORD2; INDICES; BONEINDICES; BONEWEIGHTS; }
MaterialMap :: struct { texture: Texture2D; color: Color; value: float32; }
MaterialMapIndex :: enum s32 {
    ALBEDO; METALNESS; NORMAL; ROUGHNESS; OCCLUSION; EMISSION; HEIGHT; CUBEMAP; IRRADIANCE; PREFILTER; BRDF; DIFFUSE :: ALBEDO;
    SPECULAR :: METALNESS;
}
Material :: struct { shader: Shader; maps: [] MaterialMap; params: [4] float32; id: u64; }
Transform :: struct { translation: Vector3; rotation: Quaternion; scale: Vector3 = .{1, 1, 1}; }
BoneInfo :: struct { name: string; parent: s64; }
ModelAnimPose :: [] Transform;
ModelSkeleton :: struct { bones: [] BoneInfo; bind_pose: ModelAnimPose; }
Model :: struct {
    transform: Matrix = Math.Matrix4_Identity; meshes: [] Mesh; materials: [] Material; mesh_material: [] s64; skeleton: ModelSkeleton;
    current_pose: ModelAnimPose; bone_matrices: [] Matrix; id: u64;
}
ModelAnimation :: struct { name: string; bone_count: s64; keyframe_poses: [] ModelAnimPose; id: u64; }
```

- `Matrix` is the `Matrix4` of Jai's `Math` module. `_14`, `_24` and `_34` hold the translation. raylib calls them `m12`, `m13` and `m14`.
  `Matrix.{}` is all zeros. Start with `matrix_identity()`.
- The arrays of a `Mesh` are plain numbers, one group for each vertex: three for `vertices` and `normals`, two for `texcoords` and `texcoords2`, four for
  `tangents`, `colors`, `bone_indices` and `bone_weights`. `indices` has three numbers for each triangle. They are `u32`, `unsigned short` in raylib.
- raylib's `meshCount`, `materialCount` and `boneCount` of a model are `meshes.count`, `materials.count` and `skeleton.bones.count`.
- `RenderTexture2D` gets the field `depth: Texture2D`. This belongs to the [2D lock](Release-3-4.md#how-the-lock-works), and so do the
  [matrix calls](#matrices-and-rotations).
- `Mesh`, `Material`, `Model` and `ModelAnimation` have an `id` that raylib does not have. It decides [who releases what](#who-releases-what).

## 3D view and cameras

| raylib 6.2 | mrknlib |
| --- | --- |
| `BeginMode3D` | `begin_mode_3d :: (camera: Camera3D) -> bool, string` |
| `EndMode3D` | `end_mode_3d :: () -> bool, string` |
| `UpdateCamera` | `update_camera :: (camera: *Camera3D, mode: CameraMode)` |
| `UpdateCameraPro` | `update_camera :: (camera: *Camera3D, movement: Vector3, rotation: Vector3, zoom: float32)` |
| `GetScreenToWorldRay` | `get_screen_to_world_ray :: (position: Vector2, camera: Camera3D) -> Ray, bool` |
| `GetScreenToWorldRayEx` | `get_screen_to_world_ray :: (position: Vector2, camera: Camera3D, width: int, height: int) -> Ray, bool` |
| `GetWorldToScreen` | `get_world_to_screen :: (position: Vector3, camera: Camera3D) -> Vector2, bool` |
| `GetWorldToScreenEx` | `get_world_to_screen :: (position: Vector3, camera: Camera3D, width: int, height: int) -> Vector2, bool` |
| `GetCameraMatrix` | `get_camera_matrix :: (camera: Camera3D) -> Matrix, bool` |
| `GetCameraMatrix2D` | `get_camera_matrix_2d :: (camera: Camera2D) -> Matrix, bool` |
| `rlSetClipPlanes` | `set_clip_planes :: (near: float64, far: float64) -> bool, string` |

These calls come from raylib's `rcamera.h`:

| raylib 6.2 | mrknlib |
| --- | --- |
| `GetCameraForward` | `get_camera_forward :: (camera: *Camera3D) -> Vector3` |
| `GetCameraUp` | `get_camera_up :: (camera: *Camera3D) -> Vector3` |
| `GetCameraRight` | `get_camera_right :: (camera: *Camera3D) -> Vector3` |
| `CameraMoveForward` | `camera_move_forward :: (camera: *Camera3D, distance: float32, move_in_world_plane: bool)` |
| `CameraMoveUp` | `camera_move_up :: (camera: *Camera3D, distance: float32)` |
| `CameraMoveRight` | `camera_move_right :: (camera: *Camera3D, distance: float32, move_in_world_plane: bool)` |
| `CameraMoveToTarget` | `camera_move_to_target :: (camera: *Camera3D, delta: float32)` |
| `CameraYaw` | `camera_yaw :: (camera: *Camera3D, angle: float32, rotate_around_target: bool)` |
| `CameraPitch` | `camera_pitch :: (camera: *Camera3D, angle: float32, lock_view: bool, rotate_around_target: bool, rotate_up: bool)` |
| `CameraRoll` | `camera_roll :: (camera: *Camera3D, angle: float32)` |
| `GetCameraViewMatrix` | `get_camera_view_matrix :: (camera: *Camera3D) -> Matrix, bool` |
| `GetCameraProjectionMatrix` | `get_camera_projection_matrix :: (camera: *Camera3D, aspect: float32) -> Matrix, bool` |

- The second result of `get_world_to_screen` is false for a point behind the camera or level with it. Do not draw a label there.
- The second result of the rays and view matrices is false when the camera has no view, for example with `position` equal to `target`. The ray is then all zeros
  and the matrix is the identity. `get_camera_projection_matrix` looks only at `fovy`, `projection` and `aspect`.
- The clip planes are 0.05 and 4000. They hold for every camera until the next call. A view that has begun keeps its own. Every new window starts with
  0.05 and 4000 again. `get_camera_projection_matrix` follows them.
- Errors of `begin_mode_3d`: no open frame, a 3D or 2D view that is already open, and a camera without a view. That is when position and target are equal,
  `up` points along the view, a number is not finite or `fovy` is out of range.
- `update_camera` and the steps return nothing. They leave the camera as it was when it has no view, an amount is not finite or the result would have no view.
- `BeginMode2D`, `EndMode2D`, `GetWorldToScreen2D` and `GetScreenToWorld2D` are in the [2D interface](API-2D.md).

## Lines and basic shapes

| raylib 6.2 | mrknlib |
| --- | --- |
| `DrawLine3D` | `draw_line_3d :: (start: Vector3, end: Vector3, color: Color) -> bool, string` |
| `DrawPoint3D` | `draw_point_3d :: (position: Vector3, color: Color) -> bool, string` |
| `DrawCircle3D` | `draw_circle_3d :: (center: Vector3, radius: float32, rotation_axis: Vector3, rotation_angle: float32, color: Color) -> bool, string` |
| `DrawTriangle3D` | `draw_triangle_3d :: (v1: Vector3, v2: Vector3, v3: Vector3, color: Color) -> bool, string` |
| `DrawTriangleStrip3D` | `draw_triangle_strip_3d :: (points: [] Vector3, color: Color) -> bool, string` |
| `DrawCube` | `draw_cube :: (position: Vector3, width: float32, height: float32, length: float32, color: Color) -> bool, string` |
| `DrawCubeV` | `draw_cube :: (position: Vector3, size: Vector3, color: Color) -> bool, string` |
| `DrawCubeWires` | `draw_cube_wires :: (position: Vector3, width: float32, height: float32, length: float32, color: Color) -> bool, string` |
| `DrawCubeWiresV` | `draw_cube_wires :: (position: Vector3, size: Vector3, color: Color) -> bool, string` |
| `DrawSphere` | `draw_sphere :: (center: Vector3, radius: float32, color: Color) -> bool, string` |
| `DrawSphereEx` | `draw_sphere :: (center: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` |
| `DrawSphereWires` | `draw_sphere_wires :: (center: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` |
| `DrawCylinder` | `draw_cylinder :: (position: Vector3, radius_top: float32, radius_bottom: float32, height: float32, sides: s64, color: Color) -> bool, string` |
| `DrawCylinderEx` | `draw_cylinder :: (start: Vector3, end: Vector3, start_radius: float32, end_radius: float32, sides: s64, color: Color) -> bool, string` |
| `DrawCylinderWires` | `draw_cylinder_wires :: (position: Vector3, radius_top: float32, radius_bottom: float32, height: float32, sides: s64, color: Color) -> bool, string` |
| `DrawCylinderWiresEx` | `draw_cylinder_wires :: (start: Vector3, end: Vector3, start_radius: float32, end_radius: float32, sides: s64, color: Color) -> bool, string` |
| `DrawCapsule` | `draw_capsule :: (start: Vector3, end: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` |
| `DrawCapsuleWires` | `draw_capsule_wires :: (start: Vector3, end: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` |
| `DrawPlane` | `draw_plane :: (center: Vector3, size: Vector2, color: Color) -> bool, string` |
| `DrawRay` | `draw_ray :: (ray: Ray, color: Color) -> bool, string` |
| `DrawGrid` | `draw_grid :: (slices: s64, spacing: float32) -> bool, string` |

- A line is one pixel wide at any distance.
- A shape without a picture is no error. The call returns `true` and draws nothing. That holds for a triangle without area and for a ball without a radius.
- Errors: no open view, a number that is not finite, a position too far away to calculate with, more than 65,536 sides or rings times slices, fewer than three points in a strip.

## Models and billboards

| raylib 6.2 | mrknlib |
| --- | --- |
| `LoadModel` | `load_model :: (file_name: string) -> Model, string` |
| `LoadModelFromMesh` | `load_model_from_mesh :: (mesh: Mesh) -> Model, string` |
| `IsModelValid` | `is_model_valid :: (model: Model) -> bool` |
| `UnloadModel` | `unload_model :: (model: Model) -> bool, string` |
| `GetModelBoundingBox` | `get_model_bounding_box :: (model: Model) -> BoundingBox` |
| `DrawModel` | `draw_model :: (model: Model, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string` |
| `DrawModelEx` | `draw_model :: (model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color = WHITE) -> bool, string` |
| `DrawModelWires` | `draw_model_wires :: (model: Model, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string` **Not ready** |
| `DrawModelWiresEx` | `draw_model_wires :: (model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color = WHITE) -> bool, string` **Not ready** |
| `DrawBoundingBox` | `draw_bounding_box :: (box: BoundingBox, color: Color) -> bool, string` |
| `DrawBillboard` | `draw_billboard :: (camera: Camera3D, texture: Texture2D, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string` |
| `DrawBillboardRec` | `draw_billboard :: (camera: Camera3D, texture: Texture2D, source: Rectangle, position: Vector3, size: Vector2, tint: Color = WHITE) -> bool, string` |
| `DrawBillboardPro` | `draw_billboard :: (camera: Camera3D, texture: Texture2D, source: Rectangle, position: Vector3, up: Vector3, size: Vector2, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string` |

- `load_model` chooses the reader by the ending of the file: `.obj` with its `.mtl`, `.gltf`, `.glb` or `.iqm`. The window has to be open.
  `.vox` and `.m3d` return an error until [R8](Roadmap.md#release-order).
- **After a failed load** you get a model with one white material and no mesh, as in raylib, and the reason. Drawing it shows nothing. Release it like any other.
- Errors of `load_model`: no window, an unknown ending, a missing or damaged file. `load_model_from_mesh` needs an uploaded mesh.
- `draw_model` draws the whole model or nothing. It returns an error when a mesh or material is unloaded or `mesh_material` names a material that is missing.
- `get_model_bounding_box` turns all eight corners with `model.transform`, so the box contains the whole model.
- `set_model_mesh_material` is listed with the [materials](#materials).
- `scale` is the height of a billboard. The short forms keep it upright, the long form takes `up`. A negative size or source mirrors the picture.
  An empty or unloaded texture is an error.

## Meshes

| raylib 6.2 | mrknlib |
| --- | --- |
| `UploadMesh` | `upload_mesh :: (mesh: *Mesh, dynamic: bool) -> bool, string` |
| `UpdateMeshBuffer` | `update_mesh_buffer :: (mesh: Mesh, index: MeshBuffer, data: [] $T, offset: int) -> bool, string` |
| `UnloadMesh` | `unload_mesh :: (mesh: Mesh) -> bool, string` |
| `DrawMesh` | `draw_mesh :: (mesh: Mesh, material: Material, transform: Matrix) -> bool, string` |
| `DrawMeshInstanced` | `draw_mesh_instanced :: (mesh: Mesh, material: Material, transforms: [] Matrix, tints: [] Color = .[], cull := false) -> bool, string` |
| `GetMeshBoundingBox` | `get_mesh_bounding_box :: (mesh: Mesh) -> BoundingBox` |
| `GenMeshTangents` | `gen_mesh_tangents :: (mesh: *Mesh) -> bool, string` |
| `ExportMesh` | `export_mesh :: (mesh: Mesh, file_name: string) -> bool, string` **Not ready** |
| `ExportMeshAsCode` | `export_mesh_as_code :: (mesh: Mesh, file_name: string) -> bool, string` **Not ready** |

| raylib 6.2 | mrknlib |
| --- | --- |
| `GenMeshPoly` | `gen_mesh_poly :: (sides: int, radius: float32) -> Mesh, string` |
| `GenMeshPlane` | `gen_mesh_plane :: (width: float32, length: float32, res_x: int, res_z: int) -> Mesh, string` |
| `GenMeshCube` | `gen_mesh_cube :: (width: float32, height: float32, length: float32) -> Mesh, string` |
| `GenMeshSphere` | `gen_mesh_sphere :: (radius: float32, rings: int, slices: int) -> Mesh, string` |
| `GenMeshHemiSphere` | `gen_mesh_hemi_sphere :: (radius: float32, rings: int, slices: int) -> Mesh, string` |
| `GenMeshCylinder` | `gen_mesh_cylinder :: (radius: float32, height: float32, slices: int) -> Mesh, string` |
| `GenMeshCone` | `gen_mesh_cone :: (radius: float32, height: float32, slices: int) -> Mesh, string` |
| `GenMeshTorus` | `gen_mesh_torus :: (radius: float32, size: float32, rad_seg: int, sides: int) -> Mesh, string` |
| `GenMeshKnot` | `gen_mesh_knot :: (radius: float32, size: float32, rad_seg: int, sides: int) -> Mesh, string` |
| `GenMeshHeightmap` | `gen_mesh_heightmap :: (heightmap: Image, size: Vector3) -> Mesh, string` |
| `GenMeshCubicmap` | `gen_mesh_cubicmap :: (cubicmap: Image, cube_size: Vector3) -> Mesh, string` |

- `upload_mesh` copies the arrays to the graphics card and writes the number into `mesh.id`. Drawing uses only that copy. `dynamic` has no effect today.
- **These calls still read the arrays in memory:** `get_mesh_bounding_box`, `get_model_bounding_box`, `get_ray_collision_mesh`, `gen_mesh_tangents` and
  `update_model_animation`. Keep your arrays as long as you use one of them.
- Errors of `upload_mesh`: no window, an array of the wrong length, an index past the last vertex, a position or texture coordinate that is not finite, a mesh that is
  uploaded already, more than 16,777,216 vertices or 1 GiB. The mesh stays as it was: without a number after a failed first upload, and uploaded after a second one.
- `update_mesh_buffer` changes an array that the mesh had in `upload_mesh`. `offset` counts bytes. `data` has the type of the array: `u8` for colors and bone numbers,
  `u32` for indices and `float32` for the rest. Earlier draws of the same frame keep the old shape. The arrays in `mesh` stay as they are.
- `draw_mesh_instanced` needs no shader. `tints` is empty or as long as `transforms`. With `cull = true` it leaves out copies outside the view. raylib has neither.
- Errors of `draw_mesh` and `draw_mesh_instanced`: no open view, a mesh without an upload, a material or texture that is unloaded, a render texture without contents or one
  that is being drawn into, a matrix with numbers that are not finite, and lists of different length.
- The generators upload the mesh, so they need an open window. They return an error for a size that is not finite, for too few parts, and for an image that is too small or, in
  `gen_mesh_cubicmap`, has no black or white pixel. A plane needs 1 part along each side, the other shapes 3.
  The image stays yours.
- `gen_mesh_tangents` writes into `mesh.tangents`. Before the upload the program provides that array. A refused call changes nothing.

## Materials

| raylib 6.2 | mrknlib |
| --- | --- |
| `LoadMaterials` | `load_materials :: (file_name: string) -> [] Material, string` **Not ready** |
| `LoadMaterialDefault` | `load_material_default :: () -> Material` |
| `IsMaterialValid` | `is_material_valid :: (material: Material) -> bool` |
| `UnloadMaterial` | `unload_material :: (material: Material) -> bool, string` |
| `SetMaterialTexture` | `set_material_texture :: (material: *Material, map_type: MaterialMapIndex, texture: Texture2D) -> bool, string` |
| `SetModelMeshMaterial` | `set_model_mesh_material :: (model: *Model, mesh_id: int, material_id: int) -> bool, string` |

- `load_material_default` gives a plain white material with 12 maps. `texture.id` and `shader.id` are 0. It works before the window is open too.
- Use the names of the list as an index: `material.maps[MaterialMapIndex.DIFFUSE].color = RED;`
- The color of the material, its texture, the colors of the vertices and the tint are multiplied. Only the `.DIFFUSE` map changes the picture. The others are for shaders in a material.
- A mesh follows the filter and wrap mode of its texture.
- `Material.{}` is a plain white material too. It has no number and needs no release.
- Errors: a map or number that does not exist, a texture that is unloaded, a second release, and a release while the program draws into one of the textures.
- `draw_mesh`, `draw_mesh_instanced` and `draw_model` draw with `material.shader`. With such a shader `cull` leaves out nothing, and `tints` need an input `instanceTint`.
- `unload_material` also releases the shader. To keep it, write `material.shader = .{}` first.

## Animation

| raylib 6.2 | mrknlib |
| --- | --- |
| `LoadModelAnimations` | `load_model_animations :: (file_name: string) -> [] ModelAnimation, string` |
| `UpdateModelAnimation` | `update_model_animation :: (model: Model, anim: ModelAnimation, frame: float32) -> bool, string` |
| `UpdateModelAnimationEx` | `update_model_animation :: (model: Model, anim_a: ModelAnimation, frame_a: float32, anim_b: ModelAnimation, frame_b: float32, blend: float32) -> bool, string` |
| `UnloadModelAnimations` | `unload_model_animations :: (animations: [] ModelAnimation) -> bool, string` |
| `IsModelAnimationValid` | `is_model_animation_valid :: (model: Model, anim: ModelAnimation) -> bool` |

- Animations come from `.iqm`, `.gltf` and `.glb`. `.m3d` returns an error until [R8](Roadmap.md#release-order). `load_model_animations` works without a window.
- `frame` can lie between two poses. It repeats after the last one, and a negative frame counts back from the end. `blend` goes from 0 to 1.
- `update_model_animation` changes `current_pose` and `bone_matrices` of the model. The processor then also moves the vertices, into `anim_vertices` and `anim_normals`,
  and sends them to the graphics card. If the vertex shader of a mesh reads `vertexBoneIndices`, it has to move the vertices itself, and both arrays stay as they are.
- Errors: a file without animations, an animation or model that is unloaded, another number of bones than in the model, a frame that is not finite and a `blend` outside of 0 to 1.
  The model then keeps its pose.

## Collisions and picking

| raylib 6.2 | mrknlib |
| --- | --- |
| `CheckCollisionSpheres` | `check_collision_spheres :: (center1: Vector3, radius1: float32, center2: Vector3, radius2: float32) -> bool` |
| `CheckCollisionBoxes` | `check_collision_boxes :: (box1: BoundingBox, box2: BoundingBox) -> bool` |
| `CheckCollisionBoxSphere` | `check_collision_box_sphere :: (box: BoundingBox, center: Vector3, radius: float32) -> bool` |
| `GetRayCollisionSphere` | `get_ray_collision_sphere :: (ray: Ray, center: Vector3, radius: float32) -> RayCollision` |
| `GetRayCollisionBox` | `get_ray_collision_box :: (ray: Ray, box: BoundingBox) -> RayCollision` |
| `GetRayCollisionMesh` | `get_ray_collision_mesh :: (ray: Ray, mesh: Mesh, transform: Matrix) -> RayCollision` |
| `GetRayCollisionTriangle` | `get_ray_collision_triangle :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3) -> RayCollision` |
| `GetRayCollisionQuad` | `get_ray_collision_quad :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3) -> RayCollision` |

- These calls need no window and return no error text. Without a hit all fields of `RayCollision` are zero.
- `distance` counts in lengths of `ray.direction`, which can have any length except 0. `normal` has length 1. It is zero for a sphere with radius 0.
- Numbers that are not finite, a negative radius and a box with `min` and `max` swapped give no hit.
- A ray that starts inside a sphere or box hits the inner side. A ray that leaves the surface it starts on gives no hit.
- `get_ray_collision_mesh` takes the matrix that `draw_mesh` gets.

## Shaders

[#109](https://github.com/markinspencer/mrknlib/issues/109) has the shaders for 2D draws, 3D shapes, lines and billboards, [#120](https://github.com/markinspencer/mrknlib/issues/120) those for meshes and models.
The guide is `shaders.md`.

| raylib 6.2 | mrknlib |
| --- | --- |
| `BeginShaderMode` | `begin_shader_mode :: (shader: Shader) -> bool, string` |
| `EndShaderMode` | `end_shader_mode :: () -> bool, string` |
| `LoadShader` | `load_shader :: (vs_file_name: string, fs_file_name: string) -> Shader, string` |
| `LoadShaderFromMemory` | `load_shader_from_memory :: (vs_code: string, fs_code: string) -> Shader, string` |
| `IsShaderValid` | `is_shader_valid :: (shader: Shader) -> bool` |
| `GetShaderLocation` | `get_shader_location :: (shader: Shader, uniform_name: string) -> s32, string` |
| `GetShaderLocationAttrib` | `get_shader_location_attrib :: (shader: Shader, attrib_name: string) -> s32, string` |
| `SetShaderValue` | `set_shader_value :: (shader: Shader, loc_index: int, value: *void, uniform_type: ShaderUniformDataType) -> bool, string` |
| `SetShaderValue` | `set_shader_value :: (shader: Shader, loc_index: int, value: $T) -> bool, string` |
| `SetShaderValueV` | `set_shader_value :: (shader: Shader, loc_index: int, values: [] $T, uniform_type: ShaderUniformDataType) -> bool, string` |
| `SetShaderValueV` | `set_shader_value :: (shader: Shader, loc_index: int, values: [] $T) -> bool, string` |
| `SetShaderValueMatrix` | `set_shader_value_matrix :: (shader: Shader, loc_index: int, mat: Matrix) -> bool, string` |
| `SetShaderValueTexture` | `set_shader_value_texture :: (shader: Shader, loc_index: int, texture: Texture2D) -> bool, string` |
| `UnloadShader` | `unload_shader :: (shader: Shader) -> bool, string` |

```jai
ShaderLocationIndex :: enum s32 {
    VERTEX_POSITION; VERTEX_TEXCOORD01; VERTEX_TEXCOORD02; VERTEX_NORMAL; VERTEX_TANGENT; VERTEX_COLOR; MATRIX_MVP; MATRIX_VIEW;
    MATRIX_PROJECTION; MATRIX_MODEL; MATRIX_NORMAL; VECTOR_VIEW; COLOR_DIFFUSE; COLOR_SPECULAR; COLOR_AMBIENT; MAP_ALBEDO; MAP_METALNESS;
    MAP_NORMAL; MAP_ROUGHNESS; MAP_OCCLUSION; MAP_EMISSION; MAP_HEIGHT; MAP_CUBEMAP; MAP_IRRADIANCE; MAP_PREFILTER; MAP_BRDF;
    VERTEX_BONEIDS; VERTEX_BONEWEIGHTS; MATRIX_BONETRANSFORMS; VERTEX_INSTANCETRANSFORM; MAP_DIFFUSE :: MAP_ALBEDO;
    MAP_SPECULAR :: MAP_METALNESS;
}
ShaderUniformDataType :: enum s32 { FLOAT; VEC2; VEC3; VEC4; INT; IVEC2; IVEC3; IVEC4; UINT; UIVEC2; UIVEC3; UIVEC4; SAMPLER2D; }
ShaderAttributeDataType :: enum s32 { FLOAT; VEC2; VEC3; VEC4; }
Shader :: struct { id: u64; locs: [] s32; }
```

- **The language is raylib's GLSL 330**, translated while the program runs. raylib's files need no change if they stay within the part that works.
- **Refused with a reason:** textures other than `sampler2D`, such as cubemaps, lists of textures, more than 16 textures, named uniform blocks, more than 16 KiB of uniforms in
  one stage, and a uniform that has another type or start value in the other stage.
- **Loading.** An empty name or text means raylib's built-in stage. What the compiler refuses is reported with the file and the line. Other errors, such as a missing file or
  window, have no line. After any error the shader has `id` 0 and 32 locations of -1.
- **Names.** The library connects raylib's default names by itself: `vertexPosition`, `vertexTexCoord`, `vertexColor`, `fragTexCoord`, `fragColor`, `mvp`,
  `texture0`, `colDiffuse` and `finalColor`.
- **Scope.** `begin_shader_mode` changes 2D draws, 3D shapes, lines and billboards. Meshes and models take `material.shader` instead. A render texture starts without a shader, even inside `begin_shader_mode`.
  With an empty or unloaded shader `begin_shader_mode` returns `false` and also ends the one that was active.
- **A second texture** stays set until it is changed.
- **Values** stay until they are changed. A draw uses the values that were set before it. A location belongs to one loaded shader. With -1 the call changes nothing and returns `false`.
- **`set_shader_value`** takes `float32`, `s32`, `u32`, `Vector2`, `Vector3`, `Vector4`, small arrays and slices. The type decides, or `uniform_type` with a pointer or a slice.
  A value of the wrong type is refused. A pointer says nothing about what it points at, so there the call checks only `uniform_type`, and the program provides enough data of that type.
- **`unload_shader`** releases a shader once. Draws that wait in the frame are not disturbed.
- **The compiler is a file of its own.** `load_shader` needs `shaderc_shared.dll` beside the game, and that needs the Visual C++ runtime, installed or beside the game.
  Pass on its Apache 2.0 license too. The library loads it with the first shader and says so if something is missing. A program without shaders needs none of this.
- Direct3D 12 returns the common error. `is_shader_valid` has no reason to return and is `false` there.

## Cubemaps and stereo

| raylib 6.2 | mrknlib, **not ready** |
| --- | --- |
| `LoadTextureCubemap` | `load_texture_cubemap :: (image: Image, layout: CubemapLayout) -> TextureCubemap, string` |
| `LoadVrStereoConfig` | `load_vr_stereo_config :: (device: VrDeviceInfo) -> VrStereoConfig, string` |
| `UnloadVrStereoConfig` | `unload_vr_stereo_config :: (config: VrStereoConfig) -> bool, string` |
| `BeginVrStereoMode` | `begin_vr_stereo_mode :: (config: VrStereoConfig) -> bool, string` |
| `EndVrStereoMode` | `end_vr_stereo_mode :: () -> bool, string` |

```jai
TextureCubemap :: Texture2D;
CubemapLayout :: enum s32 { AUTO_DETECT; LINE_VERTICAL; LINE_HORIZONTAL; CROSS_THREE_BY_FOUR; CROSS_FOUR_BY_THREE; }
VrDeviceInfo :: struct {
    h_resolution: s32; v_resolution: s32; h_screen_size: float32; v_screen_size: float32; eye_to_screen_distance: float32;
    lens_separation_distance: float32; interpupillary_distance: float32; lens_distortion_values: [4] float32;
    chroma_ab_correction: [4] float32;
}
VrStereoConfig :: struct {
    projection: [2] Matrix; view_offset: [2] Matrix; left_lens_center: [2] float32; right_lens_center: [2] float32;
    left_screen_center: [2] float32; right_screen_center: [2] float32; scale: [2] float32; scale_in: [2] float32;
}
```

Cubemaps belong to [R6](Release-6.md#what-may-wait). Stereo rendering, raylib's VR calls, belongs to [R8](Roadmap.md#release-order).

## Matrices and rotations

These calls belong to the [2D lock](Release-3-4.md#how-the-lock-works), because `Matrix` is part of it. They have the names of raylib's `raymath.h`.

```jai
transpose :: Math.transpose;
matrix_identity :: () -> Matrix;
matrix_multiply :: (left: Matrix, right: Matrix) -> Matrix;
matrix_trace :: (mat: Matrix) -> float32;
matrix_determinant :: (mat: Matrix) -> float32;
matrix_invert :: (mat: Matrix) -> Matrix, bool;
matrix_translate :: (x: float32, y: float32, z: float32) -> Matrix;
matrix_scale :: (x: float32, y: float32, z: float32) -> Matrix;
matrix_frustum :: (left: float64, right: float64, bottom: float64, top: float64, near_plane: float64, far_plane: float64) -> Matrix, bool;
matrix_perspective :: (fov_y: float64, aspect: float64, near_plane: float64, far_plane: float64) -> Matrix, bool;
matrix_ortho :: (left: float64, right: float64, bottom: float64, top: float64, near_plane: float64, far_plane: float64) -> Matrix, bool;
matrix_look_at :: (eye: Vector3, target: Vector3, up: Vector3) -> Matrix, bool;
vector2_transform :: (v: Vector2, mat: Matrix) -> Vector2;
vector3_transform :: (v: Vector3, mat: Matrix) -> Vector3;
vector3_unproject :: (source: Vector3, projection: Matrix, view: Matrix) -> Vector3, bool;
nearly_equal :: (a: Quaternion, b: Quaternion, tolerance: float32 = 0.000001) -> bool;
quaternion_normalize :: (q: Quaternion) -> Quaternion;
quaternion_nlerp :: (q1: Quaternion, q2: Quaternion, amount: float32) -> Quaternion;
quaternion_slerp :: (q1: Quaternion, q2: Quaternion, amount: float32) -> Quaternion;
vector3_rotate_by_quaternion :: (v: Vector3, q: Quaternion) -> Vector3;
quaternion_cubic_hermite_spline :: (q1: Quaternion, out_tangent1: Quaternion, q2: Quaternion, in_tangent2: Quaternion, t: float32) -> Quaternion;
quaternion_transform :: (q: Quaternion, mat: Matrix) -> Quaternion;
quaternion_invert :: (q: Quaternion) -> Quaternion, bool;
quaternion_from_axis_angle :: (axis: Vector3, angle: float32) -> Quaternion;
quaternion_from_vector3_to_vector3 :: (from: Vector3, to: Vector3) -> Quaternion;
quaternion_from_euler :: (pitch: float32, yaw: float32, roll: float32) -> Quaternion;
quaternion_from_matrix :: (mat: Matrix) -> Quaternion;
quaternion_to_axis_angle :: (q: Quaternion) -> axis: Vector3, angle: float32;
quaternion_to_euler :: (q: Quaternion) -> Vector3;
quaternion_to_matrix :: (q: Quaternion) -> Matrix;
matrix_rotate :: (axis: Vector3, angle: float32) -> Matrix;
matrix_rotate_x :: (angle: float32) -> Matrix;
matrix_rotate_y :: (angle: float32) -> Matrix;
matrix_rotate_z :: (angle: float32) -> Matrix;
matrix_rotate_xyz :: (angle: Vector3) -> Matrix;
matrix_rotate_zyx :: (angle: Vector3) -> Matrix;
matrix_compose :: (translation: Vector3, rotation: Quaternion, scale: Vector3) -> Matrix;
matrix_decompose :: (mat: Matrix) -> translation: Vector3, rotation: Quaternion, scale: Vector3, ok: bool;
vector3_rotate_by_axis_angle :: (v: Vector3, axis: Vector3, angle: float32) -> Vector3;
```

| `raymath.h` | In Jai |
| --- | --- |
| `MatrixTranspose` | `transpose(mat)` |
| `MatrixAdd`, `MatrixSubtract`, `MatrixMultiplyValue` | `a + b`, `a - b`, `a * 2` |
| `MatrixToFloatV` | `transpose(mat).floats` |
| `QuaternionAdd`, `QuaternionAddValue`, `QuaternionSubtract`, `QuaternionSubtractValue` | `a + b`, `a + 1`, `a - b`, `a - 1` |
| `QuaternionMultiply`, `QuaternionScale`, `QuaternionDivide` | `a * b`, `a * 2`, `a / b` |
| `QuaternionIdentity`, `QuaternionLength`, `QuaternionLerp` | `Quaternion.{}`, `length(q)`, `lerp(a, b, amount)` |
| `QuaternionEquals` | `nearly_equal(a, b)` |

- `matrix_multiply(left, right)` applies `left` first, as in raylib. The operator reads the other way: `right * left` is the same matrix.
- A matrix that cannot be calculated is the identity, and the second result is `false`.

## Who releases what

**What the library made, it releases, once. What the program made stays with the program.** raylib's `UnloadMesh` and `UnloadModel` free every array they find.

| What | Who releases it |
| --- | --- |
| Arrays that the program put into a `Mesh` | The program |
| Arrays that the library made: those of generated and loaded meshes, new `tangents`, `anim_vertices` and `anim_normals` | `unload_mesh` or `unload_model`, together with the mesh. Never free them yourself. |
| A mesh from `upload_mesh` or `gen_mesh_*` | `unload_mesh`, or `unload_model` for a model that contains it |
| A material from `load_material_default` | `unload_material`. It also releases the textures in its maps, as in raylib. Take one out with `Texture2D.{}` to keep it. |
| A material that the program wrote itself | Nobody. It has no number. |
| A model | `unload_model`. It releases its meshes, materials and lists. Textures and shaders stay, as in raylib. |
| A model that the program put together itself | The program, part by part. `unload_model` refuses it, because it has no number. |
| Animations | `unload_model_animations`, once, with the original whole list |
| The list of `load_materials`, **not ready** | The program: `unload_material` for each one, then `array_free` for the list. `model.materials` belongs to its model instead. |
| A shader | `unload_shader`, or `unload_material` for the shader in its material |
| The second texture of a shader | The program, with `unload_texture`. The shader only borrows it. |
| A shader that did not load | `close_window`. It has no number, so `unload_shader` returns `false`. |
| `depth` of a render texture | `unload_render_texture` releases both textures. `unload_texture(target.depth)` returns `false`. |
| Everything that is left | `close_window` |

- A number in `id` is never used again. Calls that check it refuse every copy after the release, and a second release returns `false`.
- **The list of animations is known by its address, not by a number.** A later list can get the same address. Throw away every copy of the list after the release,
  also after `close_window`. A copy of a single animation has a number and is refused.
- A copy made before `upload_mesh` has no number and cannot be drawn.
- A release does not disturb what was drawn before it in the frame.
- Two models can contain the same mesh. The first `unload_model` takes it along, and the other model can no longer be drawn.
- `unload_model` does not release a mesh that the program put into `model.meshes` later.
- Do not read arrays, lists or maps of the library after their release. Their memory is gone.

## What happens after an error

- A call that can fail also returns the reason. A program may ignore it and must not crash. The first result is `false` or an empty value, for a
  shader location -1 and for a matrix the identity. Only a failed `load_model` or `load_model_from_mesh` returns something to release, a [model without meshes](#models-and-billboards).
- A refused draw draws nothing, and the frame goes on.
- A refused `begin_mode_3d` changes nothing. A 3D or 2D view that was open stays open and needs its own end call. End only what has begun. If no view was open, the 3D draws after it return `false` too.
- When a view is still open at `end_drawing`, the frame is not shown and the call returns an error. The next frame starts in 2D.
- `load_model` and `load_model_animations` also write the reason into the log.
- The first refusal that needs the Vulkan renderer writes one warning into the log for each window.

## Direct3D 12

These cases return the common error there. A ticket after R6 adds them.

- `begin_mode_3d` in a render texture, and `depth` of a render texture
- Transparent colors in lines, shapes, meshes and copies, and transparent pictures on meshes and billboards
- Colors on the vertices of a mesh
- Texture coordinates outside of 0 to 1, unless the texture has the wrap mode `.CLAMP`
- `update_mesh_buffer`, `update_model_animation`, and `gen_mesh_tangents` for a mesh that was uploaded with tangents
- Clipping and blending, and the wrap modes and filters that 2D does not have there either
- Shaders

`v0.2.1` draws two of these cases on Direct3D 12: a mesh whose picture has transparent parts, and a mesh with texture coordinates outside of 0 to 1. The
[last table of silent changes](#what-changes-for-a-program-written-for-v021) shows how.

## Where mrknlib keeps its own behavior

| Case | raylib 6.2 | mrknlib |
| --- | --- | --- |
| 3D calls outside of a view | Draw with the 2D view | Return an error |
| A render texture on a billboard | Stands upside down | Stands upright |
| `DrawMeshInstanced` | Needs a shader for it | Needs none and takes a tint for each copy |
| A cube, ball or cylinder that a negative size turns inside out | Shows its inside | Draws nothing |
| Wires of balls, cylinders and capsules | Draw some edges twice | Draw each edge once |
| A box around a turned model | Can be too small | Contains the whole model |
| Colors after a tint | Cut off | Rounded, so a value can differ by 1 |
| A negative animation frame | Shows the first pose or reads foreign memory | Counts back from the end |
| Bone weights that do not add up to 1 | Pull the vertex away | Count in proportion |
| Children of a bone that changes its size | Stay where they were | Move along |
| A glTF node with a negative scale | Shows the inside of the mesh | Shows the outside |
| A glTF file with several skins | Moves the first one | Moves all |
| Missing normals or colors in an OBJ or IQM file | Filled in | The array stays empty |
| Generated meshes with more than 65,535 corners | Break | Work |
| A ray that leaves a box from its side | Hits with a negative distance | No hit |
| A shader that does not load | The default shader takes its place | An empty shader and a reason |
| A value for a shader that is set after a draw | Can change earlier draws of the frame | Changes only later draws |
| Bad input, such as a missing file | A line in the log, or a crash | A reason as a result |

## What changes for a program written for `v0.2.1`

The [2D interface](API-2D.md) lists the changes for 2D. In 3D the compiler finds every old name. `Vec3`, `Camera3`, `begin_3d`, `end_3d`, `create_mesh`,
`release_mesh`, `draw_mesh_instances`, `load_obj` and `release_model` are gone.

| `v0.2.1` | New |
| --- | --- |
| `begin_3d`, `end_3d` | `begin_mode_3d`, `end_mode_3d` |
| `Camera3` with `fov_y`, `near` and `far` | `Camera3D` with `fovy`, and `set_clip_planes` |
| `create_mesh(vertices, indices)` with `Mesh_Vertex` | Fill a `Mesh`, then `upload_mesh` |
| `release_mesh` | `unload_mesh` |
| `draw_mesh(mesh, texture, filter, transform, tint)` | `draw_mesh(mesh, material, transform)`. Texture and color are in the material, the filter belongs to the texture. |
| `draw_mesh_instances`, `draw_mesh_instances_in_view` | `draw_mesh_instanced` with `transforms`, `tints` and `cull` |
| `load_obj` | `load_model`. It uploads the meshes, so it needs an open window. |
| `min` and `max` of a `Model` | `get_model_bounding_box` |
| `release_model` | `unload_model` |
| `Transform3` for a mesh | `Matrix`, for example from `matrix_translate` |

The calls for lit meshes keep their names: `create_lit_mesh`, `release_lit_mesh`, `draw_lit_mesh`, `draw_lit_mesh_instances` and
`draw_lit_mesh_instances_in_view`, with `Lit_Mesh`, `Lit_Mesh_Vertex`, `Directional_Light`, `Mesh_Instance` and `Transform3`. They go away when light by shader
works on both renderers.

**These changes compile and are silent** once the names are corrected:

| What | `v0.2.1` | New |
| --- | --- | --- |
| Angle of view | Radians, 60 degrees by default | Degrees, 45 by default. `fovy = PI / 3` is now an angle of about 1 degree. |
| A camera without a target | Looks at (0, 0, -1) | Looks at (0, 0, 0). `Camera3D.{}` has no direction, and `begin_mode_3d` returns an error. |
| Near and far | 0.1 and 1000 for each camera | 0.05 and 4000 for all |
| An empty transform | `Transform3.{}` changes nothing | `Matrix.{}` is all zeros. Write `matrix_identity()`. |
| Several views in one frame | Each starts with an empty depth | They share the [depth](#rules-for-3d). `clear_background` between them clears it, and the picture too. |
| Two surfaces at the same distance | The earlier one stays | The later one covers it |
| A point exactly on the far plane | Hidden | Visible |
| `draw_mesh(mesh, .{id = texture.id}, .{})` | Draws with this texture | `false`, because the second value is a material now. Put the texture into the `.DIFFUSE` map of a material and pass `matrix_identity()`. |
| A transparent color | An error | Mixed on Vulkan with what was drawn behind it before, still an error on Direct3D 12 |
| A picture with transparent parts on a mesh | Drawn solid | Mixed on Vulkan, an error on Direct3D 12 |
| Texture coordinates outside of 0 to 1 | The border of the texture | The texture repeats on Vulkan, an error on Direct3D 12. `set_texture_wrap(texture, .CLAMP)` brings the border back. |
| A triangle without area | An error | `true`, and nothing is drawn |
| A 3D view in a render texture | An error | Works on Vulkan, still an error on Direct3D 12 |
| `unload_model` | `release_model` also emptied the variable | The variable keeps its old content. Do not use it any more. |

## Not ready yet

| What | Where it goes |
| --- | --- |
| `draw_model_wires`, `load_materials`, `export_mesh`, `export_mesh_as_code` and cubemaps | [The rest of R6](Release-6.md#what-may-wait) |
| `.vox` and `.m3d` files, and stereo rendering | [R8](Roadmap.md#release-order) |
| The new drawing on Direct3D 12 | A ticket [after R6](Roadmap.md#performance-after-3d) |
| An effect of `dynamic` in `upload_mesh`, and moving bones on the graphics card without a shader of your own | The [performance work](Roadmap.md#performance-after-3d). The calls stay as they are. |
