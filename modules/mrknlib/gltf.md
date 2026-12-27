# glTF and GLB models

`load_model` reads glTF 2.0 files with the ending `.gltf` or `.glb`. It loads the
meshes, materials and pictures. Open the window first.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Robot");
    if !ok { print("%\n", error); return; }
    defer close_window();

    robot:, error = load_model("robot.glb");
    if error { print("%\n", error); return; }
    defer unload_model(robot);

    camera := Camera3D.{position = .{4, 3, 6}, target = .{0, 1, 0}};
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

| glTF | Mesh |
| --- | --- |
| `POSITION`, `NORMAL`, `TANGENT` | `vertices`, `normals`, `tangents` |
| `TEXCOORD_0`, `TEXCOORD_1` | `texcoords`, `texcoords2` |
| `COLOR_0` | `colors`, with alpha 255 if the file has none |
| Indices | `indices`. Empty if the file has none. |

| glTF | Material map |
| --- | --- |
| Base color and its texture | `ALBEDO` color and texture |
| Metal and roughness texture | Blue becomes the `METALNESS` texture, green the `ROUGHNESS` texture. Both are gray. |
| Metal and roughness factor | `value` of these two maps, only with a texture |
| Normal and occlusion texture | `NORMAL` and `OCCLUSION` texture |
| Glow color and its texture | `EMISSION` color and texture, the color only with a texture |

A material without `pbrMetallicRoughness` stays the default material.

## Pictures and other files

A picture can be inside the GLB, inside the text as `data:` or in a file beside the
model. Every format of [`load_image`](image-files.md) works.

If a picture is missing or damaged, the model loads without it and the log shows a
warning. If a `.bin` file is missing or damaged, the model does not load.

A model can only use files in its own folder and the folders inside it. Paths with
`..` that leave it, full paths and web addresses are refused.

## Errors

After an error the model is empty and nothing has to be freed. The text names the
file and the place:

```text
Could not load robot.glb. meshes[0].primitives[2]: Index 7 points to the vertex 90, but there are only 24.
```

These files are refused:

- glTF 1.0
- Files that are cut off, or with places outside their data
- Draco or Meshopt compression
- Files without any triangles
- Files whose meshes and materials need more than 1 GiB

The log shows a warning and the rest of the model loads if

- a part is not a list of triangles. Points, lines, strips and fans are left out.
- a part has no whole triangle.
- normals, tangents, texture coordinates or colors have an unusual type.
- a texture uses `KHR_texture_transform` or another set of texture coordinates than
  the first. The texture is loaded, but it can look wrong.
- the pictures need more than 4 GiB. Those after the limit are left out.

`KHR_texture_transform` is common in files made smaller with a tool such as
gltfpack. Export the model without that step if its textures look wrong.

These are ignored without a warning: morph targets, cameras, lights, texture filters
and wrapping, transparency modes and double-sided materials.

## Differences from raylib

- raylib writes a line into the log if a file cannot be read, and returns an empty
  model with the default material. Here you get an error.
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

The [checks](../../verification/scenarios/gltf.md) show the expected results.
