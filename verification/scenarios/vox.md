# Verify VOX models on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. The
link step needs `SDL3.lib` and `vulkan.lib` from there.
Run the [fixture](../fixtures/vox.jai) from the project root in PowerShell. It needs no
window and builds its files in memory.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/vox.jai -import_dir modules -exe build/vox.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The VOX fixture build failed for $backend" }
    .\build\vox.exe
    if ($LASTEXITCODE) { throw "The VOX check failed for $backend" }
}
```

Expect `462 changed bits refused, 8370 still a model` and then `PASS VOX models`. The
program exits with code `0` on success. The first mismatch prints `FAIL` with the values
and exits with code `1`. A read outside the file data hits a protected page and ends the
program. The counts are those of 2026-12-29. A change to the reader can move them.

## Check the model

The expected values are calculated by hand from the numbers in the files. The
[guide](../../modules/mrknlib/vox.md) states each rule.

| Case | Expected |
| --- | --- |
| Voxels at (1, 2, 3) and (2, 2, 3) of 4 by 5 by 6 | 10 sides from (0.25, 0.75, 3.25) to (0.75, 1, 3.5), each with its normal and color. Every triangle shows its front to the outside. |
| The voxel at Y = 0 of a model that is 1, 16, 17 or 33 deep | It starts at z = 3.75, 3.75, 7.75 and 11.75 |
| The voxel at (255, 0, 255) of 256 by 256 by 256 | From (63.75, 63.75, 63.75) to (64, 64, 64) |
| Ten colors of a file without a palette | MagicaVoxel's usual colors |
| The palette before, between and after the other parts | The same color |
| Two models in a file | The second one and a warning |
| Voxels at 15 and at 16 of a model with 2 voxels in each direction | The one at 15 stays. Those at 16 are left out, with a warning. |
| 2730, 2731, 16383 and 16384 voxels that do not touch | 1, 2, 6 and 7 meshes |
| 49,150 sides | 4 meshes. The last one has a single side. |

## Check damaged files

| Input | Expected |
| --- | --- |
| 17 wrong numbers | An error that names the place, less than 64 KiB requested, nothing left in memory |
| The file cut at every length | An error |
| Each bit flipped | An error, or a model whose indices all name a vertex. Never more memory than for 256 by 256 by 256 voxels, and nothing left. |
| Every limit of memory from 0 bytes up to what the file needs | An error about 1 GiB, never more than 256 bytes requested above the limit, nothing left |

## Check that the fixture catches mistakes

In a disposable copy of `modules`, make one of these changes to `model_files/vox.jai` at a
time.

| Change | What fails |
| --- | --- |
| Take the size as it is, without rounding it up to 16 | `the first corners` |
| Take the color with the next number | `the side of the sample` |
| Draw the sides between two voxels too | The vertices of the sample |
| Reverse the triangles | `the first triangles` |
| Put 16,384 sides into a mesh | The vertices of 2,731 single voxels |
| Do not compare the number of voxels with the size of the list | The damaged count gives no error |
| Keep voxels outside the size | The bounds check of the grid |
| Keep the grid after an error | An allocation is left |

The [comparison with raylib](models-raylib.md) reads the same files with both libraries and
draws them side by side.
