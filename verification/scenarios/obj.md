# Verify OBJ models with materials on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. The
link step needs `SDL3.lib` and `vulkan.lib` from there.
Run the [fixture](../fixtures/obj.jai) from the project root in PowerShell. It needs no
window. The texts of its files are in the fixture. It writes the materials and one picture
into a temporary folder `mrknlib-obj…` and removes it at the end.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/obj.jai -import_dir modules -exe build/obj.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The OBJ fixture build failed for $backend" }
    .\build\obj.exe
    if ($LASTEXITCODE) { throw "The OBJ check failed for $backend" }
}
```

Expect `913 changed bits refused, 783 still a model` and then `PASS OBJ models`. The
program exits with code `0` on success. The first mismatch prints `FAIL` with the values
and exits with code `1`. A read outside the text hits a protected page and ends the program.
The counts are those of 2026-12-26. A change to the reader can move them.

Run the [glTF](gltf.md), [IQM](iqm.md), [VOX](vox.md) and [M3D](m3d.md) checks too after a
change to `model_files/shared.jai`. All readers use it.

## Check the model

The expected values come from the numbers in the files, calculated by hand. The
[guide](../../modules/mrknlib/obj.md) states each rule.

| Case | Expected |
| --- | --- |
| A wall with five corners | Three triangles that start at the first corner |
| Texture coordinates `(1, 0.25)` and `0.5` | `(1, 0.75)` and `(0.5, 1)` |
| One triangle, written in 16 ways | The same three positions each time. Among them are three kinds of line ends, joined lines, negative numbers and comments. |
| A material file with a byte order mark | Its first material with the color (51, 51, 51) |
| Objects, groups and `usemtl` in nine orders | The meshes, triangles and materials of the table in the fixture |
| `Kd 0.8 0.2 0`, `Ks 0.5 0.5 0.5`, `Ke 0 0 1`, `Ns 20` | Colors (204, 51, 0), (128, 128, 128), (0, 0, 255) and the value 20 |
| Material and picture names with spaces, picture options, keys in capitals | The names without the options |
| 14 ways to write `usemtl`, each with 7 ways to write `mtllib` | The materials of the table in the fixture. Among them are names over several lines, comments behind a name and names with `#`. |
| A `usemtl` with 63 times ` #n` and a comment, beside materials with 62 and 63 of them | The material with 63 |
| `mtllib red.mtl green.mtl`, the same over two lines, with a missing file or with the same files again | The materials of both files once each, and a warning for a missing file. A file with the name `one two.mtl` comes before the two files `one` and `two.mtl`, and `red.mtl #2` before `red.mtl`. |
| Two unknown materials, one of them twice, with an empty material file and with three others | One white material and two warnings. Without `mtllib` the warning says so. |
| `oak #1.png` and `oak #1.png #2.png`, both with comments behind the name | The green and the red picture |
| `wood planks.png` beside the model, `../wood planks.png`, `C:/wood planks.png` | The picture, then two errors |
| [cabin.obj](../../assets/models/cabin.obj) | The 48 corners of the table in the fixture, in the same order |

## Check damaged files

| Input | Expected |
| --- | --- |
| 27 damaged texts | An error with the line, less than 64 KiB requested, nothing left in memory |
| Five material files that are missing, damaged or outside the folder | One warning with the reason and one for each of the two unknown materials, the model with the white default material |
| The OBJ and MTL text cut at every length | An error if a face is cut before its third corner, otherwise a model |
| Each bit of the OBJ text flipped | An error, or a model whose arrays fit together. Nothing left in memory. |
| Every memory limit from 0 up to what one triangle needs | An error about 1 GiB, nothing left in memory |
| 1000 meshes, 1000 materials or a long material file past the limit | An error for the meshes, a warning for the materials |
| A damaged material file under ten names, with steps for three and memory for two | A warning with its line three times, then seven with the limit of 134,217,728 steps. Windows counts the bytes of at most three reads. |
| The same file with memory for half of it | Ten warnings about 1 GiB. The file is not read. |
| 257 material files | An error in the line of the last one |
| 100 materials with a picture of 3 MB that cannot be read | The same error for each, after less than a second of processor time and with less than 200 MB requested |

## Look at models on the screen

The [model checks](models-3d.md) draw `cabin.obj` from the front and the back and compare
every pixel.

Build a small program with `tools/build-project.ps1` and [Vulkan validation](clear.md). Load
a file with several materials and one with faces of more than five corners from Blender.
Expect the colors of the MTL file, pictures that are not upside down, and no holes. Expect no
validation message until the program has exited.

On 2026-12-26 the
[windmill](https://webglfundamentals.org/webgl/resources/models/windmill/windmill.obj)
from Blender showed both of its materials with their pictures. A forklift from Blender
with 104 faces of 5 to 13 corners had no holes from the front and the back. These files
are not in this repository.

A comparison program read eleven files made only of triangles with raylib 6.2 as well, among
them the cabin. All meshes, positions, texture coordinates and normals agreed within 0.00001.
