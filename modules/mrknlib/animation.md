# Playing animations

An animation moves the bones of a model, and the bones pull the mesh with them. Load
the model and its animations, call `update_model_animation` once per frame, then draw
the model as usual. For this program copy the folder `assets/models` of the library beside
your `main.jai`.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Guy");
    if !ok { print("%\n", error); return; }
    defer close_window();
    set_target_fps(60);

    guy:, error = load_model("assets/models/guy/guy.iqm");
    defer unload_model(guy);
    if error { print("%\n", error); return; }
    guy.transform = matrix_rotate_x(-90 * DEG2RAD);

    animations:, error = load_model_animations("assets/models/guy/guyanim.iqm");
    if error { print("%\n", error); return; }
    defer unload_model_animations(animations);

    frame: float32;
    while !window_should_close() {
        frame += 60 * get_frame_time();
        update_model_animation(guy, animations[0], frame);

        begin_drawing();
        clear_background(DARKBLUE);
        begin_mode_3d(.{position = .{12, 10, 24}, target = .{0, 6, 0}});
        draw_model(guy, .{0, 0, 0}, 1, GOLD);
        end_mode_3d();
        end_drawing();
    }
}
```

`load_model_animations` reads `.gltf`, `.glb` and `.iqm` files. A file can have several
animations. The [animation example](../../examples/animation.jai) also shows how one
blends into another. The guides for [glTF](gltf.md#bones) and [IQM](iqm.md#bones) list
what is in a model and an animation.

This figure is in one color, because its file does not name a picture. Give it its skin after
loading, and leave out `GOLD` when you draw it:

```jai
skin:, error = load_texture("assets/models/guy/guytex.png");
if error { print("%\n", error); return; }
defer unload_texture(skin);
set_material_texture(*guy.materials[0], .DIFFUSE, skin);
```

This needs the Vulkan renderer. On Direct3D 12 `update_model_animation` returns an error
and changes nothing, so the model keeps standing in the pose of its file.

## Choose a frame

`update_model_animation(model, animation, frame)` shows one moment. `frame` can have a
fraction. 2.5 is halfway between the frames 2 and 3.

An animation repeats. For one with 60 frames:

| Frame | What you see |
| --- | --- |
| 0 | The first frame |
| 59 | The last frame |
| 59.5 | Halfway between the last and the first frame |
| 60 | The first frame again |
| -1 | The last frame |

So you can keep adding to `frame`. Subtract from it to play the animation backwards. To
stop at the end, use `min(frame, 59)`.

`animation.keyframe_poses.count` is the number of frames, `animation.name` the name.

`unload_model_animations(animations)` releases the whole list, once, and returns `ok, error`.
You cannot release a single animation or a part of the list.

## Blend two animations

```jai
update_model_animation(guy, walk, walk_frame, run, run_frame, 0.25);
```

This shows three quarters of `walk` and one quarter of `run`. Raise the last number from
0 to 1 over half a second, and the model goes from walking to running without a jump.
Both animations have to be for the same bones.

## Between two poses

A moment between two frames is a mixture of two poses, and so is a blend. A bone moves in a
straight line from one to the other, turns the short way and changes its size evenly.

If only one of the two poses is mirrored, several turns lead to the same mirror image, for
example with the scale `(-1, 1, 1)` or half a turn further with `(1, -1, 1)`. The bone uses the
one closest to the other pose. So a bone that turns by more than 90 degrees and is mirrored
within the same frame may take the short way. `model.current_pose` has the signs of the first
pose before the mirror and those of the second after it. A blend of 1 is the second pose itself.
The minus counts for a size of 0 too. A hidden bone below a mirrored parent has `-0`.

If a bone and its parent are mirrored in the same frame, the two mirrors cancel out. The bone
can still spin on the way, by 180 degrees if it is turned by 90 degrees below its parent.

If two sizes of a bone change their sign at different times within one frame, a blend with
another animation can jump in that frame.

## What the call changes

- `model.current_pose` gets the place of each bone, in the space of the model.
- `model.bone_matrices` gets the matrix that moves the vertices of each bone.
- `mesh.anim_vertices` and `mesh.anim_normals` get the moved mesh. `mesh.vertices` and
  `mesh.normals` keep the pose of the file. The first call makes the two arrays, and
  `unload_model` frees them.

A copy of a `Model` shares all this, so every copy shows the same moment. You can still
draw the model several times in one frame with different moments. Update it before each
drawing. To keep two characters apart, load the model twice.

```jai
update_model_animation(guy, walk, 0);
draw_model(guy, .{-3, 0, 0}, 1);
update_model_animation(guy, walk, 30);
draw_model(guy, .{3, 0, 0}, 1);
```

## Put something into a hand

`model.bone_matrices` moves whatever lies at a bone in the bind pose to its place in the current
moment. The sword of a figure follows its hand in three steps:

```jai
grip := guard.skeleton.bind_pose[HAND].translation;
at_hand := matrix_translate(grip.x, grip.y, grip.z);
in_hand := matrix_multiply(at_hand, guard.bone_matrices[HAND]);

sword.transform = matrix_multiply(in_hand, guard.transform);
draw_model(guard, position, 1);
draw_model(sword, position, 1);
```

1. Move the sword to the place of the hand in the bind pose.
2. Move it with the hand, after `update_model_animation`. If the hand is mirrored or changes its
   size, so does the sword.
3. Add the transform of the figure, and draw both at the same position with the same scale.

`HAND` is the number of the bone. Look for its name in `guard.skeleton.bones`. The sword has
to lie in its file as it is held in the bind pose, with the grip at `(0, 0, 0)`.

## Your own bones

A mesh that you make yourself follows bones too. Fill `bone_indices` and `bone_weights`
with four numbers for each vertex before `upload_mesh`. Then set `model.skeleton`,
`model.current_pose` and `model.bone_matrices` with one entry for each bone.

- Weights that do not add up to 1 count in proportion.
- A vertex whose four weights are 0 stays where it is.
- Meshes without bones stay as they are. So does a mesh with only one of `bone_indices` and
  `bone_weights`, as in raylib.
- A bone can change its size, also to 0 and in one direction only.
- The rotation of a bone that does not turn is `(0, 0, 0, 1)`, as in `Transform.{}`. Four zeros
  are not valid. The bone then pulls its share of each vertex to one point. A vertex that also
  hangs on other bones still follows those.

## Let a shader move the vertices

A [shader](shaders.md#meshes-and-models) in the material can do this work on the graphics card.
It reads the bones of each vertex and gets their matrices in `boneMatrices`, as in raylib 6.2:

```glsl
#version 330
#define MAX_BONES 64
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec4 vertexColor;
in vec4 vertexBoneIndices;
in vec4 vertexBoneWeights;
uniform mat4 mvp;
uniform mat4 boneMatrices[MAX_BONES];
out vec2 fragTexCoord;
out vec4 fragColor;
void main() {
    mat4 bones = mat4(0.0);
    for (int i = 0; i < 4; i++) bones += vertexBoneWeights[i]*boneMatrices[int(vertexBoneIndices[i])];
    fragTexCoord = vertexTexCoord;
    fragColor = vertexColor;
    gl_Position = mvp*bones*vec4(vertexPosition, 1.0);
}
```

The program stays the same: `update_model_animation`, then `draw_model`.

- If the vertex stage reads `vertexBoneIndices`, `update_model_animation` changes only the pose and
  `model.bone_matrices`. The vertices and `anim_vertices` stay as they are.
- `draw_model` sends the matrices. Before `draw_mesh` set them yourself, one by one, with
  `set_shader_value_matrix`.
- The list needs a place for each bone of the model. 200 matrices leave room for other values.
- Turn the normals in the shader too if it uses them.
- The shader has to deal with vertices without weights and with weights that do not add up to 1.
- Write the shader into the material before `update_model_animation`.

## Speed

Without such a shader the processor moves the vertices. In a debug build a model with 224 vertices and 14 bones
takes about 0.1 milliseconds, and ten of them take 1. raylib's robot with 7218 vertices
and 43 bones takes about 1.7. An update of the same model with the same frame costs the
same again, so skip it for models that stand still.

## Errors

The calls return `ok, error`. After an error from this list the model keeps its pose. If
the graphics card does not take the new vertices, the pose in the model has changed already.

- The model has no bones, or the animation has no frames.
- The animation is for another number of bones.
- The model or the animation is already unloaded.
- The frame is not a finite number, or the blend is not between 0 and 1.
- A vertex hangs on a bone that the model does not have.
- An array of the mesh has the wrong length.
- A bone is so far away or so large that a vertex has no finite place.

`is_model_animation_valid(model, animation)` tells you before whether both have the same
number of bones, as in raylib. It is also false if one of them is already unloaded.
`update_model_animation` checks more, for example whether the animation has a frame.

## Differences from raylib

| Case | raylib | mrknlib |
| --- | --- | --- |
| Something is wrong | Does nothing, or reads memory that is not its own | Returns an error, and a wrong argument changes nothing |
| Negative frame | Shows the first frame. From -1 on it reads memory before the list. | Counts back from the end |
| Frame beyond the end with two animations | Loses the fraction and shows the next whole frame | Keeps the fraction, as with one animation |
| `blend` outside of 0 to 1 | Does nothing | The same, with an error |
| Vertex with four weights of 0 | Moves to the origin | Stays where it is |
| Weights that do not add up to 1 | Pull the vertex towards the origin or away from it | Count in proportion |
| `anim_normals` | Can be longer or shorter than 1 | Always 1 long |
| A bone of size 0 | The normals are not numbers | The normals of the file |
| Turns of less than about 36 degrees between two poses | Nearly right | Exact. The places differ by less than 0.01 units in raylib's own models. |
| `UpdateModelAnimationEx` | A call of its own | `update_model_animation` with both animations |
| Direct3D 12 | | An error |

The [checks](../../verification/scenarios/animation.md) compare every rule with places
worked out by hand.
