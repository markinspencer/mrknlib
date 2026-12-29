# Verify M3D models and animations on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. The
link step needs `SDL3.lib` and `vulkan.lib` from there.
Run the [fixture](../fixtures/m3d.jai) from the project root in PowerShell. It needs no
window and builds its files in memory from the
[description of the format](https://bztsrc.gitlab.io/model3d). For a picture beside the model
it makes a temporary folder `mrknlib-m3d…` and removes it at the end.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/m3d.jai -import_dir modules -exe build/m3d.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The M3D fixture build failed for $backend" }
    .\build\m3d.exe
    if ($LASTEXITCODE) { throw "The M3D check failed for $backend" }
}
```

Expect these lines after about 15 seconds:

```text
48 sizes of the numbers, each plain, packed and with a preview
5585 changed bits refused, 6711 still a model
PASS M3D models
```

The program exits with code `0` on success. The first mismatch prints `FAIL` with the values
and exits with code `1`. A read outside the file data hits a protected page and ends the
program. The counts are those of 2026-12-29. A change to the reader can move them.

## Check the model

The file has three materials with a mesh each, two bones and three animations. The expected
values are calculated by hand from the numbers in the file. The
[guide](../../modules/mrknlib/m3d.md) states each rule.

| Case | Expected |
| --- | --- |
| Places in 1, 2, 4 and 8 bytes, indices in 1, 2 and 4, colors in 0, 1, 2 and 4, plain, packed, and packed behind a preview picture | The same model and animations each time |
| Places, colors and normals of the three meshes, with the scale 2 | Each mesh gets its own corners. Corners without a color are white. |
| Missing normals of a wall and a floor that share an edge | (0.71, 0, 0.71) at the edge |
| Fractions such as 64 of 127 and 51 of 255 | 0.503937 times the scale and 0.2 |
| 254 vertices with indices in 1 byte, 65,534 in 2 | The last one, one in the middle and the first |
| Skins with 1, 2, 4 and 8 weights | The first four, divided by their sum. Without any, the additional bone. |
| Root at (0, 2, 0), turned by 90° about Z, arm at (0, 2, 0) from it | Arm at (-2, 2, 0), turned by 90° |
| Arm turned about Z on a root turned about X | Its X axis points along Z, its Y axis against X |
| `wave` at 0, 17, 34 and 51 ms, with keyframes at 0 and 34 | The first keyframe, half way, the last and the first again |
| `lift` with a single keyframe at 34 ms | From the bind pose to the keyframe |
| `still`, 0 ms long, and an animation without a keyframe | One frame, and left out |
| 255 and 256 bones | All of them, then a model without bones, a warning and an error for the animations |
| Two blocks of voxels with 6 cells, 4 of them full | 24 sides with their colors, all fronts outside |
| A material three times, a missing one, two with an unknown property, shapes and surfaces | The warnings of the guide, one line for each kind |
| Pictures in the file, beside it, with and without `.png`, missing, and outside the folder | The picture or its error |
| Three materials with the same two pictures | Two pictures to load, each with three places for its texture |

## Check damaged files

| Input | Expected |
| --- | --- |
| 52 wrong numbers, the text form and another file | An error that names the place, less than 128 KiB requested at once, nothing left in memory. If only the animations are damaged, the model still loads, and the other way round. |
| Four files cut at every length, with the old and with the matching file size | An error |
| Each bit of three files flipped | An error, or a model whose bones and materials exist. Nothing left in memory. |
| Every limit of memory up to what the file needs | An error about 1 GiB, nothing left |
| 6 and 7 frames allowed for three animations with 7 | An error with the limit, then the animations |
| 175 and 176 steps allowed for 7 frames with 2 bones and 32 letters | An error with the limit, then the animations |
| Blocks of 4294967295 by 4294967295 by 4294967295 and 1024 by 1024 by 127 voxels without cells | An error, after less than a second of processor time and with less than 200 MB requested |
| A block without a width, height or depth and 4294967295 on the other sides, beside one voxel | The 12 triangles of the voxel, as quickly |
| A name with 60,000 letters that is used 50,000 times | An error with the limit of 134,217,728 steps, as quickly |
| Two materials with that name, and a picture with it | A warning of less than 300 letters and an error of less than 200 |
| 64 MiB of zeros packed into 64 KiB where 1 MiB is allowed | An error, as quickly |
| 15,984 and 16,384 triangles that alternate between two materials | A mesh for each, then an error about 1 GiB, as quickly |
| A voxel block cut at each of its 12 bytes, beside a triangle | An error that names the part `VOXD` |
| A PNG that promises 4,000 by 4,000 pixels where 8 MiB are allowed, and one with 23,000 by 23,000 | An error about 4 GiB and about 1 GiB, less than 4 MiB requested at once |

## Check that the fixture catches mistakes

In a disposable copy of `modules`, make one of these changes at a time.

| Change in `model_files` | What fails |
| --- | --- |
| Read an index above 127 as negative | `254 vertices` |
| Leave out the scale, `1 - v` or the white for corners without a color | The values of the cloth |
| Give a mesh the number of its material without adding 1 | `the materials of the meshes` |
| Keep only the last triangle of a missing normal | `the normals of the cloth` |
| Multiply the turns of parent and child the other way round | `an arm turned about Z on a root turned about X` |
| A pose every 16 ms, or stay in the last keyframe | `the root at 17 of 34 ms`, `the root after the last keyframe` |
| Do not divide the weights by their sum | `the weights of the skin` |
| Leave out one check of an index, a length or a limit | Its row in the tables of damages and limits |
| Return after an error without freeing the model | `left 24 allocations` |
| Draw the sides between two voxels too | The vertices of the voxels |
| Warn for each material with a repeated name or an unknown property | `the messages are` |
| Make a picture for each use | `three materials with the same two pictures` |
| Count the pixels of a picture after decoding it | `a picture that promises 4000 pixels a side` |
| Leave out the 64 KiB for a mesh | `16384 changes of the material` |

The [comparison with raylib](models-raylib.md) reads the same files with both libraries and
draws them side by side.
