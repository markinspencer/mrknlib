# glTF and GLB models

`load_model` reads glTF 2.0 files with the ending `.gltf` or `.glb`. It loads the
meshes, materials, pictures and bones. `load_model_animations` reads the
[animations](#animations) of the same files. Open the window first. For this program put a model
of your own beside your `main.jai` as `robot.glb`.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Robot");
    if !ok { print("%\n", error); return; }
    defer close_window();

    robot:, error = load_model("robot.glb");
    defer unload_model(robot);
    if error { print("%\n", error); return; }

    camera := Camera3D.{position = .{6, 6, 6}, target = .{0, 2, 0}};
    while !window_should_close() {
        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_3d(camera);
        draw_model(robot, .{0, 0, 0}, 1);
        end_mode_3d();
        end_drawing();
    }
}
```

`unload_model` frees the meshes and materials. As in raylib it keeps the textures,
because several models can share them. To free them too, do this before you unload
the model:

```jai
for material: robot.materials for material.maps {
    if it.texture.id unload_texture(it.texture);
}
```

## What you get

- Each part of each mesh becomes one entry in `model.meshes`. A mesh that several
  nodes use is there once per node.
- The corners already contain the position, rotation and scale of their node and
  its parents. `model.transform` changes nothing at first.
- `model.materials[0]` is the default material. Material 0 of the file is
  `model.materials[1]`, and so on. `model.mesh_material[i]` is the material of mesh `i`.
- All nodes are loaded, whichever scene they belong to.
- A node that mirrors its mesh, for example with the scale `(-1, 1, 1)`, still shows the
  outside. This counts together with its parents, so a mirror inside a mirror is a normal
  mesh again. The order of the corners is reversed for that, and a mesh without `indices`
  gets some. Do not reverse them again in your program. This is worked out once, when the
  model loads. If an animation mirrors a mesh without a skin later, you see the inside of its
  faces. A closed mesh then shows its far side. A flat one disappears if the mirror reverses its
  corners on the screen. For a mesh in the XY plane, a minus on X does that and one on Z does not.

| glTF | Mesh |
| --- | --- |
| `POSITION`, `NORMAL`, `TANGENT` | `vertices`, `normals`, `tangents` |
| `TEXCOORD_0`, `TEXCOORD_1` | `texcoords`, `texcoords2` |
| `COLOR_0` | `colors`, with alpha 255 if the file has none |
| Texture coordinates as `u8` or `u16` | Fractions from 0 to 1. Without `normalized` in a file with `KHR_mesh_quantization` they are the whole numbers of the file. |
| Indices | `indices`. Empty if the file has none, except for a mirrored mesh. |

| glTF | Material map |
| --- | --- |
| Base color and its texture | `ALBEDO` color and texture |
| Metal and roughness texture | Blue becomes the `METALNESS` texture, green the `ROUGHNESS` texture. Both are gray. |
| Metal and roughness factor | `value` of these two maps, only with a texture |
| Normal and occlusion texture | `NORMAL` and `OCCLUSION` texture |
| Glow color and its texture | `EMISSION` color and texture, the color only with a texture |

A material without `pbrMetallicRoughness` stays the default material.

## Bones

The joints of a skin become the bones of the model, with their names and in their
order. The [IQM guide](iqm.md#bones) lists the fields. Unlike there, a parent can come
after its children. The model stands in its bind pose until you play an animation.

- **Meshes without a skin.** A hat below the joint of the head follows the head. So do
  wheels and doors that an animation moves without any joint. Each of them gets a bone
  with the name of its node.
- **Several skins.** All their joints are in one list. A joint that two skins share is
  there once. If they bind it at different places, it is there once for each place. Two places
  are the same if they are at most a hundred-thousandth of the size of the smaller skin apart
  and their turn and scale differ by at most a hundred-thousandth of the scale. If three or more
  places are that close together, the order of the skins can decide which of them share a bone.
  The size of a skin is the distance from its first joint to the one farthest away. So a skin
  with one joint only shares a bone at exactly the same place.
- **Far from the origin.** A `float32` near 1,000,000 has steps of 0.0625, so smaller distances
  can get lost there. Keep figures near the origin and move them with `model.transform`.
- **A parent that is larger in one direction.** If its child is turned by 45 degrees, the
  child gets slanted, which a `Transform` cannot hold. The bone keeps its position, the
  direction and length of its X axis and its volume. The joints below it stand in the exact
  place. A mesh without a skin below it is placed as if there were no slant.
- **Mirrored bones.** A negative scale stays on its axis, as in raylib. A bone with the
  scale `(-1, 1, 1)` below a parent with `(1, -1, 1)` has `(-1, -1, 1)`. A node with a `matrix`
  that mirrors has a minus on all three axes and a rotation that fits. The
  [animation guide](animation.md#between-two-poses) says what happens if a bone is mirrored
  during an animation.
- **A rotation of four zeros** means no turn. That is only a help for faulty files. Write
  `(0, 0, 0, 1)` in your own.
- **At most 256 bones.** A model with more loads without bones and stands still. The log
  shows a warning, and `load_model_animations` returns an error.
- **At most four bones for each vertex.** If the file has more, the four strongest of the
  first eight stay, and the log shows a warning.

## Animations

This program plays the first animation of a file:

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Robot");
    if !ok { print("%\n", error); return; }
    defer close_window();
    set_target_fps(60);

    robot:, error = load_model("robot.glb");
    defer unload_model(robot);
    if error { print("%\n", error); return; }

    animations:, error = load_model_animations("robot.glb");
    if error { print("%\n", error); return; }
    defer unload_model_animations(animations);

    camera := Camera3D.{position = .{6, 6, 6}, target = .{0, 2, 0}};
    frame: float32;
    while !window_should_close() {
        frame += 60 * get_frame_time();
        ok, error = update_model_animation(robot, animations[0], frame);
        if !ok { print("%\n", error); return; }

        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_3d(camera);
        draw_model(robot, .{0, 0, 0}, 1);
        end_mode_3d();
        end_drawing();
    }
}
```

The [animation guide](animation.md) explains frames, blending and how to put something into
the hand of a figure.

- An animation has 60 frames per second, whatever the file uses. One of 1.5 seconds has
  91 frames, because the first and the last moment both count.
- Each animation has its own length. Its name is empty if the file has none.
- Straight, stepped and curved movement works (`LINEAR`, `STEP` and `CUBICSPLINE`).
- Between two frames the model is between their poses, also with `STEP`. A step in frame 30
  is half done at 29.5. Round `frame` down with `floor` from `Math` if it has to happen at
  once.
- Nothing is shown after the last whole sixtieth of a second. A step after 0.51 seconds, at
  the end of the animation, is missing, because the last frame is at 0.5.
- What an animation does not move stays where the file puts its node. That can be another
  place than in the bind pose.
- A mesh that starts with the size 0 has its full size until the first
  `update_model_animation`.
- Morph targets and cameras do not move. If the animations of a file move nothing else,
  you get an error. Beside other animations they stay in the list, so the numbers are those
  of the file, and the model stands still.

raylib's animated [robot.glb](https://github.com/raysan5/raylib/tree/6.2/examples/models/resources/models/gltf)
is free to use (CC0). Download it and put it beside your program. The number 10 in its
list is the walk, number 6 the run.

## Pictures and other files

A picture can be inside the GLB, inside the text as `data:` or in a file beside the
model. Every format of [`load_texture`](images.md) works.

If a picture is missing or damaged, the model loads without it and the log shows a
warning. If a `.bin` file is missing or damaged, the model does not load.

A model can only use files in its own folder and the folders inside it. Paths with
`..` that leave it, full paths and web addresses are refused.

## Errors

After an error you get a model with one material and no mesh. `unload_model` frees it too,
so `defer unload_model(model);` goes directly after `load_model`. The text names the file
and the place, and is also printed:

```text
Could not load robot.glb. meshes[0].primitives[2]: Index 7 points to the vertex 90, but there are only 24.
```

These files are refused:

- glTF 1.0
- Files that are cut off, or with places outside their data
- Draco or Meshopt compression
- Files without any triangles
- Files that need more than 1 GiB of memory. Their `.bin` files count too, the pictures
  do not.
- More than 262,144 nodes, or as many joints in one skin
- Sparse values whose indices do not rise
- Files that take more than 134,217,728 steps to read. In every frame a bone is 8 steps,
  a channel 3, and each node from a bone up to the top of the scene 1. Each pair of joints
  that has to be compared is 1 step.
- Skins without joints, with joints that do not exist, or with a bind matrix that cannot
  be inverted
- Vertices that hang on a joint that their skin does not have

A model with damaged animations still loads. `load_model_animations` then returns an empty
list and an error, for example if

- an animation moves a node that does not exist.
- its times run backwards or are not finite.
- it has too few places for its times, or an unknown kind of movement.
- all its animations together have more than 1,048,576 frames, or 4.8 hours. With 50 bones
  the steps are used up earlier: after an hour if the bones only turn, and after 40
  minutes if they also move and change size.
- none of its animations moves a bone or a mesh.

The log shows a warning and the rest of the model loads if

- a part is not a list of triangles. Points, lines, strips and fans are left out.
- a part has no whole triangle.
- normals, tangents, texture coordinates, colors or weights have an unusual type.
- it has more than 256 bones, or vertices with more than four.
- a texture uses `KHR_texture_transform` or another set of texture coordinates than
  the first. The texture is loaded, but it can look wrong.
- a picture needs more than 1 GiB, which is 16,384 by 16,384 pixels with 4 bytes each.
- the pictures need more than 4 GiB. Those after the limit are left out. Each use in a
  material counts the picture file, its pixels and 256 KiB for the texture. A damaged
  picture counts too, and a JPEG counts its pixels once for every 24 scans.

`KHR_texture_transform` is common in files made smaller with a tool such as
gltfpack. Export the model without that step if its textures look wrong.

These are ignored without a warning: morph targets, cameras, lights, texture filters
and wrapping, transparency modes and double-sided materials.

## Differences from raylib

- raylib only writes a line into the log if a file cannot be read. Here you get an
  error too.
- raylib keeps a part without positions as an empty mesh. Here it is left out.
- A node with a negative scale mirrors its mesh. raylib then shows the inside of the
  mesh. Here the outside stays visible, as glTF demands.
- Normals always have the length 1. In raylib they get longer or shorter with the
  scale of the node.
- Tangents follow the rotation and scale of the node and have the length 1. raylib
  also adds the position of the node to them.
- Colors are rounded. raylib cuts them off, so they can differ by 1.
- raylib ignores sparse accessors and leaves out positions, normals and other values
  of some number types. Here all number types of glTF work.
- raylib keeps only the lower 16 bits of an index. Here a mesh can have more than
  65535 corners.
- raylib does not find a picture whose name is written with `%20` for a space.
- raylib also opens pictures outside the folder of the model.

Bones and animations differ in these cases:

| Case | raylib | mrknlib |
| --- | --- | --- |
| Several skins | Only the first one moves | All of them |
| Animations without a skin | Not loaded | Move their meshes |
| A mesh without a skin | Follows a joint only if it hangs directly on it | Also with nodes between them |
| The node of a mesh with a skin | Moves the mesh too, so some models lie on their side | Ignored, as glTF demands |
| Nodes with a matrix above the joints | Ignored | Count |
| Nodes between the joints | Stand still in animations | Move |
| A skin without bind matrices | Binds each joint at the place of its node | Binds all with the identity matrix, as glTF demands |
| `STEP` | Never shows the last place | Shows it in the last frame, if there is one at that time |
| An animation that turns a mesh without a skin inside out | Not loaded | Shows the inside of the mesh |
| `CUBICSPLINE` | Wrong curves for places and sizes if two times are not one second apart, and nearly right ones for turns | The curves of the file |
| Turns, places and sizes as whole numbers | Ignored | Work |
| A bone that comes before its parent | Gets a wrong place in animations | Works |
| A parent that is larger in one direction, with a turned child | Multiplies the sizes axis by axis, so the children stand in the wrong place | The right place, without the slant |
| Eight bones for a vertex | Keeps the last four | Keeps the four strongest |
| More than 256 bones | Vertices follow wrong bones | The model stands still, with a warning |
| Length of an animation | Counts the first skin | Counts every node that the animation moves |
| Names of bones and animations | Cut off after 31 letters | As long as in the file |

The [checks](../../verification/scenarios/gltf.md) show the expected results.
