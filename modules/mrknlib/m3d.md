# M3D models and animations

`load_model` reads [Model 3D](https://bztsrc.gitlab.io/model3d) files with the ending `.m3d`,
`load_model_animations` their animations. This program plays the first animation of a file:

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Walker");
    if !ok { print("%\n", error); return; }
    defer close_window();
    set_target_fps(60);

    walker:, error = load_model("walker.m3d");
    defer unload_model(walker);
    if error { print("%\n", error); return; }

    animations:, error = load_model_animations("walker.m3d");
    if error { print("%\n", error); return; }
    defer unload_model_animations(animations);

    camera := Camera3D.{position = .{2, 1.5, 2}, target = .{0, 0.7, 0}};
    frame: float32;
    while !window_should_close() {
        frame += get_frame_time() * 1000 / 17;
        update_model_animation(walker, animations[0], frame);

        begin_drawing();
        clear_background(DARKBLUE);
        begin_mode_3d(camera);
        draw_model(walker, .{0, 0, 0}, 1);
        end_mode_3d();
        end_drawing();
    }
}
```

Only the binary form of M3D can be read, packed or not. The text form with the ending `.a3d`
gives an error. raylib does not read it either.

## Model

- Triangles that follow each other in the file and have the same material become one mesh.
  Triangles that alternate between two materials give a mesh each, as in raylib.
- `model.materials[0]` is the usual white material. The materials of the file follow in their
  order. `model.mesh_material[i]` is the number of the material of mesh `i`, or 0 if its
  triangles have none.
- Each corner of a triangle gets a vertex of its own. `indices` stay empty.
- Voxels in the file become triangles too, only the sides that you can see from outside.
  They get no texture.

| M3D | Mesh |
| --- | --- |
| Places, multiplied by the scale of the file | `vertices` |
| Texture coordinates | `texcoords`. The file counts `v` from the bottom, a mesh from the top, so you get `1 - v`. |
| Normals | `normals`. Missing ones are calculated from the triangles around the vertex. |
| Colors of the vertices | `colors`. A color with the alpha 0 becomes white. |
| Skin | `bone_indices` and `bone_weights` |

`texcoords`, `colors`, `bone_indices` and `bone_weights` stay empty if no corner of the mesh
has them. The colors are also left out if the mesh has a material and none of its vertices
has the color `(0, 0, 0, 0)`, which stands for no color. Then only the material counts, as in
raylib.

| M3D material | Material map |
| --- | --- |
| Diffuse color and picture (`Kd`) | `DIFFUSE` color and texture |
| Specular color, exponent and picture (`Ks`, `Ns`) | `SPECULAR` color, value and texture |
| Emission color and picture (`Ke`) | `EMISSION` color and texture |
| Ambient picture (`Ka`) | `OCCLUSION` texture |
| Bump picture (`Km`) | `NORMAL` texture |
| Sheen (`Ps`) | `NORMAL` value |
| Metalness and roughness (`Pm`, `Pr`) | `METALNESS` and `ROUGHNESS` value |
| Metalness picture | `ROUGHNESS` texture, as in raylib |

`SPECULAR` and `METALNESS` are two names of the same map. If a material has both an exponent
and a metalness, the later one in the file stays.

The usual shader only uses the `DIFFUSE` map. The [shader guide](shaders.md) shows how your own
shader gets the others.

A picture can be inside the file or beside it. For the name `bark` the file `bark.png` is used
if it exists, otherwise `bark`. Every format of [`load_texture`](images.md) works.
A picture is read once for each name, also if several materials use the name. The names `bark`
and `bark.png` count as two, so `bark.png` is then read twice. Each material gets a texture of
its own, so you can unload one material and keep the others. `unload_model` keeps the textures.
The [glTF guide](gltf.md) shows how to free them.

## Bones

The [IQM guide](iqm.md#bones) lists the fields. In M3D

- the last bone is an additional one with the name `NO BONE`. It never moves. Vertices without a
  bone hang on it, as in raylib.
- a bone has a place and a turn, but no size.
- a file can have up to 255 bones. A model with more loads without bones and stands still. The
  log shows a warning, and `load_model_animations` returns an error.
- each vertex hangs on up to four bones. If the file has more, the first four count.

## Animations

- There is a pose every 17 milliseconds, as in raylib. That is why the program above adds
  `1000 / 17` for each second. An animation of one second has 58 frames.
- An animation shorter than 17 milliseconds has one frame.
- What an animation does not move stays as in the bind pose.
- Bones move and turn evenly from one keyframe of the file to the next. After the last keyframe
  the model is back in its first one, as in raylib.
- A file without animations gives an error.

The [animation guide](animation.md) explains frames and blending.

## Errors

After an error `load_model` returns a model with one material and no mesh. `unload_model`
frees it too, so you can write `defer unload_model(model);` directly after the call.
`load_model_animations` returns an empty list, which you do not have to free. The text names
the file and the place, and is also printed:

```text
Could not load walker.m3d. faces[12]: It uses the vertex 90, but there are only 24.
```

These files are refused:

- Files of another type and the text form
- Files that are cut off, or whose packed content is damaged
- Files without a triangle or voxel. `load_model_animations` reads them.
- Vertices, texture coordinates, normals, colors, bones or names that are not in the file
- Faces with more than three corners
- Bones that come before their parent
- Places, texture coordinates or material values that are not finite numbers
- Models or animations that need more than 1 GiB of memory. The finished data counts, and
  64 KiB for each mesh. For a moment, reading can take two to three times as much, and about
  five times with millions of tiny parts or materials.
- More than 5,592,405 triangles in a row with the same material. They become one mesh.
- More than 1,048,576 frames in all animations together
- Files that take more than 134,217,728 steps to read. Each voxel is a step, empty ones too.
  Each letter of a name is 2 steps whenever the file uses the name. Each bone is 8 steps in
  every frame.

None of 127,000 files with random damage got stuck in a test. A file that somebody built to be
slow can keep the program busy for minutes. Remember that if players can add their own models.

The log shows a warning and the rest of the model loads if

- a picture is missing or damaged, or lies outside the folder of the model. There is one line
  for each picture, also if many materials use it.
- a picture needs more than 1 GiB, which is 16,384 by 16,384 pixels with 4 bytes each.
- the pictures need more than 4 GiB. Those after the limit are left out. A picture counts its
  file, its pixels and 256 KiB for the texture. Each further use in a material counts 4 bytes
  for a pixel and 256 KiB.
- a face names a material that is not in the file. It gets the usual one.
- a name belongs to several materials. The first one is used. One line tells how many are
  left out.
- materials have a property that M3D does not define. The properties after it are left out.
  One line tells how many materials that are.
- the file has mathematical shapes (`SHPE`) or calculated surfaces (`PROC`). They are left out.

Labels, notes and the preview picture are ignored without a warning.

## Differences from raylib

- raylib only writes a line into the log if a file cannot be read. Here you get an error
  too.
- If a mesh has a material and a vertex without a color, raylib makes all its vertices with
  the alpha 0 invisible. Its own example `seagull.m3d` cannot be seen for that reason. Here
  they are white.
- raylib looks for pictures in the folder in which the program runs, and reads only PNG files.
  It also opens pictures outside that folder.
- raylib calculates missing normals with an approximation. They differ by up to 0.002. If only
  some triangles lack them, raylib also uses memory that it has not cleared, so the normals
  change from one start of the program to the next.
- raylib turns bones between two keyframes with an approximation. In its examples that is
  up to 0.3 degrees.
- raylib adds empty meshes for materials that no triangle uses.
- raylib returns an animation without a frame if it is shorter than 17 milliseconds.
- The numbers in `bone_indices` with the weight 0 are 0. raylib writes 255.
- raylib fills missing texture coordinates with zeros. Here the array stays empty.
- `model.current_pose` starts as the bind pose. raylib fills it with zeros.
- raylib cuts names off after 32 bytes.
- raylib does not check all numbers in damaged files.

The [checks](../../verification/scenarios/m3d.md) show the expected results.
