# Verify IQM models and animations on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. The
link step needs `SDL3.lib` and `vulkan.lib` from there.
Run the [fixture](../fixtures/iqm.jai) from the project root in PowerShell. It needs no
window and builds its own file in memory. For a picture beside the model it makes a
temporary folder `mrknlib-iqm…` and removes it at the end.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/iqm.jai -import_dir modules -exe build/iqm.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The IQM fixture build failed for $backend" }
    .\build\iqm.exe
    if ($LASTEXITCODE) { throw "The IQM check failed for $backend" }
}
```

Expect `2015 changed bits refused, 7297 still a model` and then `PASS IQM models`. The
program exits with code `0` on success. The first mismatch prints `FAIL` with the values
and exits with code `1`. A read outside the file data hits a protected page and ends the
program. The counts are those of 2026-12-26. A change to the reader can move them.

Run the [glTF checks](gltf.md), the [checks of its bones](gltf-bones.md) and those of
[OBJ](obj.md), [VOX](vox.md) and [M3D](m3d.md) too after a change to `model_files/shared.jai`.
All readers use it.

## Check the model

The file has two meshes with 3 and 4 vertices and three bones. The expected values are
calculated by hand from the numbers in the file. The
[guide](../../modules/mrknlib/iqm.md) states each rule.

| Case | Expected |
| --- | --- |
| Values of both meshes | Each mesh gets its own vertices. The corners of each triangle are reversed, as in raylib. |
| Weights 255, 204 and 51 | 1, 0.8 and 0.2 |
| Bone 9 of 3 with the weight 0 | Bone 0 |
| Root at (1, 0, 0), turned by 90° around Z, twice as large | The same place |
| Arm at (1, 0, 0) from the root, turned by 90° around X | (1, 2, 0), rotation (0.5, 0.5, 0.5, 0.5), size 2 |
| Hand at (0, 0, 3) from the arm, half as high | (7, 2, 0), size (2, 1, 2) |
| Root twice as wide, arm at 1 turned by 90° around Z, hand at 1 from the arm | Arm at (2, 0, 0) with the size (1, 2, 1), hand at (2, 1, 0) |
| The same with 45° | Hand at (3.41, 0.71, 0). The arm is 1.58 long and 1.26 wide, without the slant. |
| The same with 90° and a root mirrored along X | Hand at (-1, 1, 0). Arm and hand have the size (-1, 1, 1) and are turned by -90°. |
| Arm mirrored along X, below a root mirrored along Y | Both signs stay on their axes |
| A rotation of four zeros | No turn |
| Half way between two frames and between the last and the first, and at the end of a blend, with a root that is flat, has the size 0 or gets mirrored | The arm of the same cases in the [glTF checks](gltf-bones.md#movement). |
| The hand in the frames 0 and 1 of `wave` and in `rest` | (4, 0, 6), (4, 2, 2) and (5, 0, 4) |
| The same file without meshes and bones | Both animations. The model gives an error. |
| A mesh without triangles, unusual number types, no bones | Left out, with a warning for the first two |
| `skin.png` beside the model, `../skin.png` | The picture, then an error |

## Check damaged files

| Input | Expected |
| --- | --- |
| 56 wrong numbers | An error that names the place, less than 64 KiB requested, nothing left in memory. If only the animations are damaged, the model still loads, and the other way round. |
| The file cut at every length, with the old and with the matching file size | An error if a needed part is missing |
| Each bit flipped | An error, or a model whose vertices and bones exist. Nothing left in memory. |
| Every limit of memory from 0 bytes up to what the file needs | An error about 1 GiB, never more than 256 bytes requested above the limit, nothing left |
| 1048577, 18000000 and 4294967295 frames without numbers | An error with the limit of 1,048,576 frames, after less than a second of processor time and with less than 200 MB requested |
| 0 to 3 frames allowed for two animations with 3 | An error with the limit, then both animations |
| 20 and 21 steps allowed for three lists of 7 vertices | An error with the limit, then the model |
| 17 bones in 1048576 frames without numbers | An error with the limit of 134,217,728 steps, after less than a second of processor time and with less than 200 MB requested |
| 71 and 72 steps allowed for two animations with 3 frames and 3 bones | An error with the limit, then both animations |
| A picture of 3 MB that cannot be read, used 100 times | The same error each time, after less than a second of processor time and with less than 200 MB requested |

## Look at a model on the screen

Build a small program with `tools/build-project.ps1` and [Vulkan validation](clear.md). It
loads `guy.iqm` and draws it with `guytex.png` as its `DIFFUSE` texture. The files come from the
[raylib examples](https://github.com/raysan5/raylib/tree/master/examples/models/resources/models/iqm).
[@culacant](https://github.com/culacant) made them and gave them away under
[CC0](https://creativecommons.org/publicdomain/zero/1.0/). The
[animation example](../../README.md#play-an-animation) has a copy.

Expect a yellow figure with a face, arms stretched out to the sides and readable letters
`R` and `L` on its legs. Expect no validation message until the program has exited.

On 2026-12-26 a comparison program read both files with raylib 6.2 as well. The mesh, all 14
bones, the bind pose and the 61 frames of `jump` agreed within 0.000002. The frames of `dance`
have the same turns and sizes, but places that differ by up to 3.41, because children follow
the size of their parent only here. An independent calculation with matrices gave the places
that this reader returns.
