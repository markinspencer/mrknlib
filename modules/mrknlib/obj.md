# OBJ models

`load_model` reads OBJ files with the ending `.obj` and the materials and pictures that
belong to them. Open the window first.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Windmill");
    if !ok { print("%\n", error); return; }
    defer close_window();

    windmill:, error = load_model("models/windmill.obj");
    defer unload_model(windmill);
    if error { print("%\n", error); return; }

    camera := Camera3D.{position = .{4, 3, 6}, target = .{0, 1, 0}};
    while !window_should_close() {
        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_3d(camera);
        draw_model(windmill, .{0, 0, 0}, 1);
        end_mode_3d();
        end_drawing();
    }
}
```

`unload_model` frees the meshes and materials and keeps the textures. The
[glTF guide](gltf.md) shows how to free them.

## Meshes

Each object (`o`), each group (`g`) and each change of the material (`usemtl`) starts a
new entry in `model.meshes`. Objects and groups without faces are left out.

| OBJ | Mesh |
| --- | --- |
| `v x y z` | `vertices` |
| `vt u v` | `texcoords`. The file counts `v` from the bottom, a mesh from the top, so you get `1 - v`. |
| `vn x y z` | `normals` |
| `f` | Triangles. A face with more corners is cut into triangles that all start at its first corner. |

- Each corner of a triangle gets a vertex of its own. `indices` and `colors` stay empty.
- `texcoords` or `normals` stay empty if no corner of the mesh has them. If only some
  corners have them, the others get `(0, 0)` and `(0, 1, 0)`.
- Corners can be written as `1`, `1/2`, `1//3` or `1/2/3`. Negative numbers count
  back from the last line of that kind, so `-1` is the newest one.
- A `\` at the end of a line continues it on the next line, also in names and in the
  material file. The parts of a name are joined with one space.

Faces that bend inwards can look wrong, because the cut goes across the gap. Export such a
model with triangles only.

## Materials

The line `mtllib windmill.mtl` names a file with materials. All its materials are in
`model.materials`, in the same order. `model.mesh_material[i]` is the material of mesh `i`.

| MTL | Material map |
| --- | --- |
| `Kd` | `DIFFUSE` color. White if there is a picture, black if the line is missing. |
| `map_Kd` | `DIFFUSE` texture |
| `Ks`, `map_Ks` | `SPECULAR` color and texture |
| `Ke` | `EMISSION` color |
| `map_Bump`, `bump` | `NORMAL` texture |
| `Ns` | `value` of the `NORMAL` map |
| `disp` | `HEIGHT` texture |

- Without a material file the model has one white default material.
- Faces without a material, or with a name that no file has, get the first material. The
  log shows a warning for each unknown name once, also if the material file is empty or
  missing.
- If two materials have the same name, the faces get the first one.
- Options such as `-s 2 2 1` before the name of a picture are skipped. They do not change
  the model.

Material files and pictures have to be in the folder of the OBJ file or in a folder
inside it. All names start at the folder of the OBJ file. Every format of
[`load_texture`](images.md) works.

Names of materials, pictures and material files can contain spaces and `#`:

| Line | Meaning |
| --- | --- |
| `usemtl Lawn Green` | The material `Lawn Green` |
| `usemtl Paint #2 # blue` | The first of `Paint #2 # blue`, `Paint #2` and `Paint` that exists |
| `usemtl Lawn Green # grass` | `Lawn Green`, if no material has the whole text as its name |
| `map_Kd planks.png # oak` | The picture `planks.png`, if no file has the whole text as its name |
| `mtllib my colors.mtl` | The file `my colors.mtl` |
| `mtllib red.mtl green.mtl` | Both files in this order, if there is no file `red.mtl green.mtl` |

- Of a name with more than 63 ` #`, only the whole text and the 63 longest beginnings are tried.
- Several files in one `mtllib` line are separated by spaces. Give a file with a space in its
  name a line of its own.
- Quotes belong to the name. `mtllib "my colors.mtl"` does not find `my colors.mtl`.
- A `\` at the end of a line with a ` #` does not continue the line, because it can belong to a
  comment. Break such a name before the `#` or not at all.

### Material files without a model

`load_materials(file_name)` reads an `.mtl` file and returns its materials in the order of
the file. The rules above apply. Names of pictures start at the folder of the material file.

```jai
paints, error := load_materials("models/paints.mtl");
defer {
    for paints unload_material(it);
    array_free(paints);
}
if error { print("%\n", error); return; }
draw_mesh(wall, paints[0], matrix_translate(0, 1, 0));
```

- `unload_material` also releases the pictures of the material. Each material has its own,
  even if two of them name the same file.
- The names are not in the materials, so go by the order.
- A file that is missing, damaged or has no material gives an error, which is also printed,
  and an empty list. A picture that cannot be loaded gives a warning, and its map stays
  empty.
- Open the window first, because the pictures go to the graphics card.

## Errors

After an error of `load_model` you get a model with one material and no mesh. `unload_model` frees it too,
so `defer unload_model(model);` goes directly after `load_model`. The text names the file,
the line and the reason, and is also printed:

```text
Could not load windmill.obj. Line 812: A corner uses the position 90, but there are only 24.
```

These files are refused:

- Files without faces, or with a face of fewer than three corners
- Positions, texture coordinates or normals that are not finite numbers. A number can have up to 64 characters.
- Corners that use a line that is not there
- More than 256 material files
- Models that need more than 1 GiB of memory

The log shows a warning and the rest of the model loads if

- a material file is missing or damaged. All materials of this file are left out.
- the material files have more than 134,217,728 bytes together. Those after the limit are
  left out. A damaged file counts too, once for each name that the OBJ file gives it.
- a picture is missing or damaged.
- a material file or picture lies outside the folder of the model. Full paths such as
  `C:\textures\wood.png` are outside too.
- a picture needs more than 1 GiB, which is 16,384 by 16,384 pixels with 4 bytes each.
- the pictures need more than 4 GiB. Those after the limit are left out. Each use in a
  material counts the picture file, its pixels and 256 KiB for the texture. A damaged
  picture counts too, and a JPEG counts its pixels once for every 24 scans.

These are ignored without a warning: lines and points, curves, smoothing groups (`s`),
colors behind a position, transparency (`d`, `Tr`) and all other lines.

## Differences from raylib

- raylib only writes a line into the log if a file cannot be read. Here you get an error
  too.
- `load_materials` looks for pictures in the folder of the material file. raylib looks in the
  folder in which the program runs.
- raylib leaves out faces with more than five corners. Here they are drawn.
- raylib starts a new mesh at the wrong place if the file has faces with four or five corners.
- raylib gives faces before the first `usemtl` the material that comes next. Here they
  get the first material.
- raylib does not find materials with a space in their name.
- raylib reads only the last `mtllib` line, as the name of a single file.
- raylib does not read `map_Bump` with a capital letter, as Blender writes it, and does
  not find pictures behind an option.
- raylib loses faces that go on in the next line.
- raylib moves a corner to `(0, 0, 0)` if its position is not in the file.
- raylib fills missing normals, texture coordinates and colors. Here these arrays stay empty
  if the mesh has none.
- Colors are rounded. raylib cuts them off, so they can differ by 1. `Kd 0.5` with a
  single number is gray here and dark red in raylib.
- raylib also opens files outside the folder of the model.

The [checks](../../verification/scenarios/obj.md) show the expected results.
