# IQM models and animations

IQM files contain meshes, bones and animations. `load_model` reads the model from a
file with the ending `.iqm`, `load_model_animations` its animations. Open the window
before you load a model.

```jai
load_guard :: () -> Model, [] ModelAnimation, string {
    guard, error := load_model("guard.iqm");
    if error {
        unload_model(guard);
        return .{}, .[], error;
    }
    animations:, error = load_model_animations("guard.iqm");
    if error {
        unload_model(guard);
        return .{}, .[], error;
    }
    return guard, animations, "";
}
```

Free both with `unload_model(guard)` and `unload_model_animations(animations)`.

The animations can also be in a file of their own, as in raylib's `guy.iqm` and
`guyanim.iqm`. `load_model` returns an error for a file without a mesh.

```jai
guy, error := load_model("assets/models/guy/guy.iqm");
defer unload_model(guy);
if error { print("%\n", error); return; }
guy.transform = matrix_rotate_x(-90 * DEG2RAD);

animations:, error = load_model_animations("assets/models/guy/guyanim.iqm");
if error { print("%\n", error); return; }
defer unload_model_animations(animations);
```

The transform makes a model stand up if Z points up in its file, as in these two. Without
it the model lies on its back, as in raylib.

The [animation example](../../examples/animation.jai) draws and plays these files. Check the
result of `draw_model` once:

```jai
ok:, error = draw_model(guy, .{0, 0, 0}, 1);
if !ok print("%\n", error);
```

The [errors of meshes](3d.md#errors-of-meshes) tell you what to do when it returns one.

## Model

- Each mesh of the file becomes one entry in `model.meshes`, with a material of its
  own in `model.materials`.
- `model.mesh_material[i]` is the number of that material. Meshes without a triangle
  are left out, and the log shows a warning.
- The material name in the file is the name of a picture beside the model. That
  picture becomes the `DIFFUSE` texture. If it is missing, the model loads without it
  and the log shows a warning. Set your own texture with `set_material_texture`.

A mesh gets `vertices`, `texcoords`, `normals`, `colors`, `indices`, `bone_indices` and
`bone_weights`. An array stays empty if the file does not have it.

`unload_model` keeps the textures. The [glTF guide](gltf.md) shows how to free them.

## Bones

| Field | Content |
| --- | --- |
| `model.skeleton.bones[i].name` | Name of the bone |
| `model.skeleton.bones[i].parent` | Number of its parent, or -1. A parent always comes before its children. |
| `model.skeleton.bind_pose[i]` | Place of the bone when the mesh stands still |
| `model.current_pose[i]` | The same at first |
| `model.bone_matrices[i]` | The identity matrix at first |
| `mesh.bone_count` | Number of bones of the model, or 0 if the file does not tie the vertices to bones. raylib leaves it at 0. |
| `mesh.bone_indices` | Four bones for each vertex |
| `mesh.bone_weights` | How strongly each of the four pulls, from 0 to 1 |

Every place is a position, rotation and scale in the space of the model, not relative
to the parent. The scale of a bone is along its own axes.

If a parent is larger in one direction and its child is turned by 45 degrees, the child
gets slanted. A `Transform` cannot hold this slant. The child keeps its position, the
direction and length of its X axis and its volume. Its own children stand in the exact place.

A negative scale stays on its axis, as in raylib. The
[animation guide](animation.md#between-two-poses) says what happens if a bone is mirrored
during an animation.

A rotation of four zeros means no turn. That is only a help for faulty files. Write
`(0, 0, 0, 1)` in your own.

## Animations

| Field | Content |
| --- | --- |
| `animation.name` | Name of the animation |
| `animation.bone_count` | Number of bones in each pose |
| `animation.keyframe_poses[frame][bone]` | Place of the bone in this frame, in the space of the model |

[Playing animations](animation.md) shows how to put a model into a frame.

The file also names the frames per second. As in raylib you do not get this number.
An animation can have no frames.

## Errors

After an error `load_model` returns a model with one material and no mesh. `unload_model`
frees it too, so you can write `defer unload_model(model);` directly after the call.
`load_model_animations` returns an empty list, which you do not have to free. The text names
the file and the place, and is also printed:

```text
Could not load guard.iqm. meshes[0]: Vertex 12 hangs on the bone 9, but there are only 5.
```

These files are refused:

- Files of another type and IQM version 1
- Files that are cut off, or with places outside their data
- Positions, bones or frames with numbers that are not finite
- Bones that come before their parent
- Models or animations that need more than 1 GiB of memory
- More than 1,048,576 frames in all animations together
- Files that take more than 134,217,728 steps to read. Each vertex is a step in every list
  of positions, normals or texture coordinates. Each bone is 8 steps in every frame. That
  is enough for 335,544 frames with 50 bones, or 93 minutes at 60 frames per second.

Pictures outside the folder of the model are left out with a warning. So is a picture that
needs more than 1 GiB, which is 16,384 by 16,384 pixels with 4 bytes each, and all pictures
after the first 4 GiB. Each mesh counts its picture file, the pixels and 256 KiB for the
texture. A damaged picture counts too, and a JPEG counts its pixels once for every 24 scans.

Positions, normals and texture coordinates have to be `float32`, and colors, bone numbers
and weights `u8`. Without such positions the model is refused. Other values are left out
with a warning.

## Differences from raylib

- If a parent bone has another size, its children move with it in an animation. raylib
  makes them larger but leaves them where they were. The arms, legs and head then sink
  into the body, for example in the animation `dance` of raylib's `guyanim.iqm`.
- raylib multiplies the sizes of parent and child axis by axis, also if the child is
  turned. Here the size of the parent counts along the axes of the parent.
- raylib only writes a line into the log if a file cannot be read. Here you get an error
  too.
- raylib reads damaged files without checking their numbers.
- raylib loads a bone that comes before its parent with the wrong place.
- raylib fills missing normals, texture coordinates, bone numbers and weights with zeros.
  Here these arrays stay empty.
- `model.current_pose` starts as the bind pose. raylib fills it with zeros.
- raylib cuts names off after 32 bytes.
- raylib also opens pictures outside the folder of the model.
- raylib keeps only the lower 16 bits of an index. Here a mesh can have more than 65535
  corners.

As in raylib, tangents are ignored.

The [checks](../../verification/scenarios/iqm.md) show the expected results.
