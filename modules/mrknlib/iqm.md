# IQM models and animations

IQM files contain meshes, bones and animations. `load_model` reads the model from a
file with the ending `.iqm`, `load_model_animations` its animations. Open the window
before you load a model.

```jai
load_guard :: () -> Model, [] ModelAnimation, string {
    guard, error := load_model("guard.iqm");
    if error return .{}, .[], error;
    animations:, error = load_model_animations("guard.iqm");
    if error {
        unload_model(guard);
        return .{}, .[], error;
    }
    return guard, animations, "";
}
```

Free both with `unload_model(guard)` and `unload_model_animations(animations)`. The
animations can also be in a file of their own without a mesh. `load_model` returns an
error for such a file.

## Model

- Each mesh of the file becomes one entry in `model.meshes`, with a material of its
  own in `model.materials`.
- `model.mesh_material[i]` is the number of that material. Meshes without a triangle
  are left out, and the log shows a warning.
- The material name in the file is the name of a picture beside the model. That
  picture becomes the `DIFFUSE` texture. If it is missing, the model loads without it
  and the log shows a warning. Set your own texture with `set_material_texture`.
- As in raylib the model keeps the axes of the file. If Z points up in the file, the
  model lies on its back. Set `model.transform = matrix_rotate_x(-PI / 2)` to make it
  stand up.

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
| `mesh.bone_count` | Number of bones of the model, or 0 if the file does not tie the vertices to bones |
| `mesh.bone_indices` | Four bones for each vertex |
| `mesh.bone_weights` | How strongly each of the four pulls, from 0 to 1 |

Every place is a position, rotation and scale in the space of the model, not relative
to the parent.

## Animations

| Field | Content |
| --- | --- |
| `animation.name` | Name of the animation |
| `animation.bone_count` | Number of bones in each pose |
| `animation.keyframe_poses[frame][bone]` | Place of the bone in this frame, in the space of the model |

The file also names the frames per second. As in raylib you do not get this number.
An animation can have no frames.

## Errors

After an error the result is empty and nothing has to be freed. The text names the file
and the place:

```text
Could not load guard.iqm. meshes[0]: Vertex 12 hangs on the bone 9, but there are only 5.
```

These files are refused:

- Files of another type and IQM version 1
- Files that are cut off, or with places outside their data
- Positions, bones or frames with numbers that are not finite
- Bones that come before their parent
- Models or animations that need more than 1 GiB of memory

Pictures outside the folder of the model are left out with a warning. So are all pictures
after the first 4 GiB.

Positions, normals and texture coordinates have to be `float32`, and colors, bone numbers
and weights `u8`. Without such positions the model is refused. Other values are left out
with a warning.

## Differences from raylib

- If a parent bone has another size, its children move with it in an animation. raylib
  makes them larger but leaves them where they were. The arms, legs and head then sink
  into the body, for example in the animation `dance` of raylib's `guyanim.iqm`.
- raylib writes a line into the log if a file cannot be read, and returns an empty
  model. Here you get an error.
- raylib reads damaged files without checking their numbers.
- raylib loads a bone that comes before its parent with the wrong place.
- raylib fills missing normals, texture coordinates, bone numbers and weights with zeros.
  Here these arrays stay empty.
- `model.current_pose` starts as the bind pose. raylib fills it with zeros.
- raylib cuts names off after 32 bytes.

As in raylib, tangents are ignored.

The [checks](../../verification/scenarios/iqm.md) show the expected results.
