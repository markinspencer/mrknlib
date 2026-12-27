# Verify glTF and GLB models on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. The
link step needs `SDL3.lib` and `vulkan.lib` from there.
Skins and animations have [their own checks](gltf-bones.md).
Run the [fixture](../fixtures/gltf.jai) from the project root in PowerShell. It
needs no window and builds its own files in memory. For files beside a model it
makes a temporary folder `mrknlib-gltf…` and removes it at the end.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/gltf.jai -import_dir modules -exe build/gltf.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The glTF fixture build failed for $backend" }
    .\build\gltf.exe
    if ($LASTEXITCODE) { throw "The glTF check failed for $backend" }
}
```

Expect `5391 changed bits refused, 1425 still a model` and then `PASS glTF models`
after about ten seconds. The program exits with code `0` on success. The first
mismatch prints `FAIL` with the values and exits with code `1`. A read outside the
file data hits a protected page and ends the program. The counts are those of 2026-12-26. A
change to the reader can move them.

The expected values follow from the glTF 2.0 format and from geometry. The
[guide](../../modules/mrknlib/gltf.md) states each rule.

## Check meshes

| Case | Expected |
| --- | --- |
| Three corners without indices or material | One triangle, no other arrays, the default material |
| A mesh in a turned node below a parent that is moved and scaled | (1, 0, 0) lands at (12, 2, 0) |
| A matrix that doubles X | Moved corners. The normal (0.707, 0.707, 0) becomes (0.447, 0.894, 0). |
| A matrix that slants Y towards X | (0, 1, 0) lands at (1, 1, 0) |
| A node with the scale (-1, 1, 1), with and without indices | The front of the triangle points to (-1, 1, 1). The sign of the tangents flips. |
| Positions as `u16`, normalized `s16` and `s8` | 65535 stays 65535, -32768 becomes -1, -128 stays -128 |
| Texture coordinates as `float32`, `u8` and `u16`, with and without `normalized` | 255 and 65535 become 1 |
| Texture coordinates as `u8` and `u16` without `normalized`, in a file that names `KHR_mesh_quantization` | 255 stays 255, 65535 stays 65535. Normalized ones and colors still become fractions. |
| Colors as `u8`, `u16` and `float32`, with three and four numbers | 0.2 becomes 51, a missing alpha 255, and 9 becomes 255 |
| Indices as `u8`, `u16` and `u32`, one index too many, five loose corners | Whole triangles only |
| Mixed positions and texture coordinates in one block, sparse values with and without a base | Each value at its place |
| Lines, strips, a part without positions, one with two indices, texture coordinates with one number | Left out, with one warning for each of the three reasons |

## Check materials and pictures

| Case | Expected |
| --- | --- |
| The base color (0.2, 0.4, 0.6, 0.8) | (51, 102, 153, 204) |
| Material 1 of the file, a part without one | Material 2 and material 0 of the model |
| Metal, roughness and glow without a texture | The values of the default material |
| The same with a texture | 0.25, 0.75 and (255, 51, 0, 255) |
| Pictures in the GLB, as `data:` and in `parts/rough metal.png` | The pixels that were written, green as roughness and blue as metalness |
| A picture that does not exist | An error that names it |
| `KHR_texture_transform`, `texCoord` 1 | The model loads with one warning. `texCoord` 0 gives none. |
| Four uses of a picture in a file of 300 KB, with room for two | Two pictures, then errors about the limit, nothing left in memory |

## Check damaged files

| Input | Expected |
| --- | --- |
| 53 wrong numbers, names and types in a healthy text | An error that names the place, at most 1 MiB requested, nothing left in memory |
| Text and GLB cut at every length | An error |
| Each bit of a GLB flipped | An error or a model whose indices are valid, nothing left in memory |
| A GLB chunk that is too long, 20000 nested brackets | An error |
| A buffer beside the model under a name with `%20`, and 12 names that leave the folder or name a device | The first loads, the others give an error |
| 40 nodes that share a mesh of 48 MB, materials past the limit | An error about 1 GiB, nothing left in memory |
| 100000 entries in the lists of textures, accessors, skins and extensions, with 1 MiB allowed | An error about 1 GiB, less than 2 MiB requested |
| 262144 nodes, then one more | The first file loads, the second gives an error with the limit |

## Check files that repeat their parts

These files are small, but want gigabytes or minutes. Each one has to end after less than a
second of processor time, request less than 200 MB and leave nothing in memory.

| File | Expected |
| --- | --- |
| 1000 buffers that name the same file of 1 MB | The corners from the last buffer |
| A buffer file and a `data:` text past the limit | An error about 1 GiB that names the buffer |
| 1000 parts that share 1048576 sparse values | The three normals each part needs |
| The same with equal indices | An error that names the accessor |
| 100 materials with a picture of 3 MB that cannot be read | The same error for each use |
| 100 images that name the same damaged PNG of 1000 by 1000 pixels, as a file and as a buffer view | The same error for each. The other 99 request less than the size of the file. |
| A damaged and a healthy PNG of the same length, as buffer views and as `data:` text | An error for the first, the second loads |
| A damaged PNG under four names, with room for two | Its error twice, then an error about 4 GiB |
| 262145 and 3000000 nodes, 3000000 joints in one skin | An error with the limit |

## Look at models on the screen

Build the program from the [guide](../../modules/mrknlib/gltf.md) with
`tools/build-project.ps1` and [Vulkan validation](clear.md). Load these files from
the [Khronos sample assets](https://github.com/KhronosGroup/glTF-Sample-Assets) and the
[raylib examples](https://github.com/raysan5/raylib/tree/master/examples/models/resources/models/gltf).
Do not add them to the repository.

| File | Expected |
| --- | --- |
| `CesiumMilkTruck.glb` | A white truck with a blue and green picture on the side and roof, four wheels in place |
| `NegativeScaleTest.glb` | Six green check marks |
| `robot.glb` | An orange robot with gray hands and feet, made of 19 meshes |
| `Duck.glb` | A yellow duck with an eye and an orange beak |
| `BoxVertexColors.glb` | A box with a different color at each corner |
| `Box With Spaces.gltf` | A dark box with a green glTF logo on each side |
| `BoomBox.glb`, drawn 50 times larger | A black and gray radio. At its real size of 2 cm it can lie in front of the near plane. |
| `Box.gltf` with Draco | An error that names Draco, and the window stays open |

Expect no validation message until the program has exited.
