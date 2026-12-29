# Compare VOX and M3D models with raylib

A [program](../fixtures/models_raylib.jai) loads each file with mrknlib and with raylib 6.2,
prints how many of their numbers differ, and draws both models side by side. It takes files of
the other formats too.

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Jacket's
`Extensions/Raylib` supplies raylib. Both windows stay hidden. The models come from the
[raylib 6.2 source](https://github.com/raysan5/raylib/releases/tag/6.2). Set `$source` to its
folder. The authors of the VOX files are unknown, so do not copy them into the project. The
[VOX](vox.md) and [M3D](m3d.md) fixtures write more files into the folder that you give them.
Run this from the project root in PowerShell.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/models-raylib/$(Get-Date -Format yyyyMMdd-HHmmss)"
$samples = New-Item -ItemType Directory "$run/samples"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/models-raylib-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    foreach ($name in 'vox', 'm3d', 'models_raylib') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "$package/$name.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The build of $name failed for $backend" }
    }
    & "$package/vox.exe" $samples.FullName
    & "$package/m3d.exe" $samples.FullName
    $models = Get-ChildItem "$source/examples/models/resources/models/vox/*.vox", "$source/examples/models/resources/models/m3d/*.m3d", "$samples/*.vox", "$samples/*.m3d"
    & "$package/models_raylib.exe" $output.FullName $models.FullName > "$output/table.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/table.log" }
    (Select-String -LiteralPath "$output/table.log" -Pattern '^[\w-]+\.(vox|m3d)$|[1-9]\d* differ|white$|VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 (debug|ERROR|WARNING|CORRUPTION)').Line
}
```

Open the pictures in the two folders. raylib is on the left. A name with `-moved` shows the
first animation after a third of its frames. The program counts a pixel as different if red,
green or blue is more than 2 of 255 apart, and a number if it is more than 0.00001 apart.
Texture coordinates that mrknlib leaves out count as zeros, because raylib fills them with
zeros. If other values are missing, all of them differ.

The only allowed Direct3D 12 message is warning 820 about a clear value. Expect no Vulkan
validation errors or warnings.

## Results of 2026-12-29

Both renderers gave the numbers of this table.

| File | Meshes and vertices | What differs | Pixels that differ |
| --- | --- | --- | --- |
| `chr_knight.vox` | 1, 2,920 | Nothing | 0 of 54,905 |
| `chr_sword.vox` | 1, 2,040 | Nothing | 0 of 57,717 |
| `fez.vox` | 3, 189,232 | Nothing | 0 of 62,404 |
| `monu9.vox` | 3, 138,304 | Nothing | 0 of 58,100 |
| `suzanne.m3d` | 1, 2,904 | Nothing | 0 of 45,813 |
| `cesium_man.m3d` | 1, 14,016 | Poses by up to 0.13 degrees and 0.0003 units | 0 of 25,937, moved 8 of 23,040 |
| `seagull.m3d` | 1, 603 | raylib makes all vertices invisible. Poses by up to 0.28 degrees and 0.21 units, in a model about 80 units wide. | All. With the vertices visible 0 of 9,725, moved 10 of 9,821 |
| `voxels-8.m3d` to `voxels-64.m3d` | 1, 144 | Nothing | 0 of 51,653 |
| `flag-8.m3d` to `flag-64.m3d` | 3, 15 | See below | With the vertices visible 0 of 82,321, moved 88 of 48,337 |
| `two-voxels.vox`, `two-models.vox`, `16384-voxels.vox` | 1, 40; 1, 24; 7, 393,216 | Nothing | At most 2 at the edges |
| `usual-colors.vox`, `last-side.vox` | 1, 72; 4, 196,600 | raylib shows no color without a palette and loses the last side of `last-side.vox` | All |

The M3D files with the name `flag` contain what raylib handles in another way.

- The normals that the file does not have differ by 0.0017. In some runs raylib is far off. For
  triangles that have normals it adds up memory that it has not cleared.
- raylib makes two vertices without a color invisible.
- Between two keyframes, raylib's approximation is 0.05 degrees off.
- raylib gives the animation `still`, which is 0 ms long, no frame.

raylib turns bones with an approximation, in `m3d_pose` of `m3d.h`. With the same formula in a
scratch copy of this reader, the poses of `seagull.m3d` and `cesium_man.m3d` agreed within
0.000025.
