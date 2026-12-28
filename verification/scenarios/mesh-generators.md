# Verify generated meshes on Windows

This checks the calls of the [mesh generator guide](../../modules/mrknlib/generated-meshes.md)
and [rays at a mesh](../../modules/mrknlib/collisions.md#rays-at-a-mesh). It compares them
with raylib 6.2 and with results from geometry, then draws twelve meshes in a real window.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Jacket's
`Extensions/Raylib` supplies raylib 6.2, which opens a hidden window of its own. Run this
from the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/mesh-generators/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/mesh-generators-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/mesh_generators.jai -import_dir modules -exe "$package/mesh_generators.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/mesh_generators.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|pixels show|rays hit|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
}
```

The only allowed Direct3D 12 message is warning 820 about a clear value.

Expect `1998 of 4000 rays hit the torus, raylib misses 0 of them`,
`63017 pixels show the generated meshes` and `PASS generated meshes` on both renderers,
the line that loads `VK_LAYER_KHRONOS_validation` on Vulkan, `Direct3D 12 debug layer enabled.`
on Direct3D 12, and no Vulkan validation errors or warnings. The [fixture](../fixtures/mesh_generators.jai)
stops at the first mismatch, prints `FAIL` and exits with code `1`.

## Compared with raylib

Each corner has to match in its order, with its position within 0.000002 of the size, its
normal within 0.0005 and its texture coordinates within 0.000001. Indices match exactly.

| Meshes | Arguments |
| --- | --- |
| Sphere, hemisphere, ring, knot, plane | 3 to 7 rings with 3 to 7 slices, a plane with 1 to 5 parts, in the sizes 0.001, 1, 2.5 and 1000 |
| Polygon, cylinder, cone | 3 to 9 parts in the same sizes, a cylinder with 300 |
| Cube, height map, cubic map | The same sizes, images of 3 by 2 pixels |
| Hemisphere | raylib leaves out triangles of a hemisphere until its first sphere, so the fixture makes a sphere before each one |
| Finer meshes | Sphere 64 by 64, ring 16 by 32, knot 16 by 128 |
| Ring and knot | `radius` -1 and 0.05, for a knot also 5 |
| Negative and zero sizes | Same positions. If the mesh is mirrored, the normals can be opposite. |
| Tangents | Cube, ring, knot, height map and hemisphere. Triangles without area, at the pole of the hemisphere, do not count, because rounding decides there. |
| Rays | 4000 random rays at a turned and moved ring. Every hit of raylib is a hit here at the same distance and point, within 0.0005 and 0.001. |

## Calculated from geometry

| Mesh | Expected |
| --- | --- |
| Every shape, the ring with 32 by 32 and the knot with 16 by 128 parts | Normals of length 1 on the visible side, texture coordinates from 0 to 1 |
| Cube, sphere, cylinder, cone, ring, knot, a single white pixel | Closed. Every edge has exactly one triangle on each side with equal corners, and the volume is positive. With a negative height the volume of a cylinder is negative, and the normals still face the visible side. |
| Cube 2 by 3 by 5 | Volume 30, as for a white pixel of this size |
| Cylinder and cone with 4 to 12 slices | Area of the regular polygon times the height, a third of it for a cone |
| Sphere, hemisphere and ring with 32 by 32 parts | Between 98% and 100% of the round shape |
| Height map from 0, 51, 102 and 153, 204, 255 with size (4, 10, 6) | A flat slope. Height equals X plus Z, all normals are (-1, 1, -1) with length 1, and its box is (0, 0, 0) to (4, 10, 6). |
| Height map with four colors | The height is the mean of red, green and blue. Alpha does not count. |
| Polygon with 6 sides and radius 2 | Faces up. A ray hits it 1.99 along Z, where it has a corner, and misses 1.99 along X, where it has a side. |
| Cubic map: white, white, black in the first row, black, gray, white in the second | 36 triangles. Rays meet walls, roof, floor and ceiling at the calculated places, and nothing at the gray pixel. |
| Tangents of a plane with 1, 25 and 40,000 parts | (1, 0, 0, -1) everywhere. A second call writes into the same array. |
| Tangents of a triangle that is not uploaded | (1, 0, 0, 1) in the array of the program. Without an array an error, and the mesh gets none. |
| Tangents of a mesh that was uploaded with tangents | New values |
| The same mesh with twice as many vertices | An error, with and without an array in `mesh.tangents`. The array keeps its values. |
| Ray at a cube that is moved and stretched | Distance 3.5 at (7, 0, 0). A ray from inside meets the wall. |
| Cube with a wrong `triangle_count`, with the corners of its nearest side left out, empty mesh | Only complete triangles count, so the ray meets the far side. An empty mesh is never hit. |
| Box around (1, -2, 3) and (4, -5, 6) | (1, -5, 3) to (4, -2, 6) |
| Triangle (1, 1, 1), (3, 1, 1), (1, 3, 1) with arrays of the program | Before and after `upload_mesh` a ray hits it at the distance 3, and its box is (1, 1, 1) to (3, 3, 1). After `unload_mesh` there is no hit and no box. |
| 4000 random rays through a sphere of 24 by 24 parts | All hit, so there is no gap between the triangles |
| Plane with 90,601 and sphere with 540,000 corners | Rays at random places hit the plane at the calculated point. The sphere has its volume. |
| Fewer than 3 parts, 0 or negative parts, up to 2^63 - 1 parts, sizes with NaN, infinity or minus infinity, images of one pixel or one row, a gray cubic map, no window, tangents of an unloaded mesh | The error of the [guide](../../modules/mrknlib/generated-meshes.md#errors) and an empty mesh |
| All shapes, maps, tangents and errors | No array is left after `unload_mesh` |

## The picture

The run writes `generated.png` with two rows of six meshes, seen from above and turned a
little. The first row has a polygon, a plane, a cube, a sphere, a hemisphere and a cylinder. The
second has a cone, a ring, a knot, a height map, a cubic map and a plane with 179,998 more
triangles than the first. All show a texture of 4 by 4 colors.

The fixture projects every triangle itself and compares each pixel. A pixel has to show
the color at its middle or 0.02 pixels beside it. Look at the picture too. Surfaces must
be in front of what they cover, and no mesh may show its inside.

## See the checks fail

Each of these changes in `mesh_generators.jai` or `collisions_3d.jai` makes the fixture fail:

| Change | What reports it |
| --- | --- |
| Swap the rows and columns of a round shape, two corners of a triangle or the texture coordinates of a plane | The comparison with raylib |
| Leave out the bottom of a cylinder, or let the first and last slice of a sphere have corners of their own | The same, and without it `is open at` |
| Turn the knot, an end of the cylinder or one side of the cube around | The same, and without it `is inside out` or `points into it` |
| Keep the normals of the unit shape when it is stretched | The same, and without it `points into it` |
| Take only the red of a height map | `the height of a colored pixel` |
| Build a wall of the cubic map towards every pixel that is not white | `18 sides of three blocks and two rooms` |
| Keep a temporary array | `arrays with ... bytes were never released` |
| Leave out a check of the arguments | `expected the error` |
| Cut indices to 16 bits | `a plane with 90,601 corners` |
| Clamp the radius of a hemisphere before the check for infinity | `expected the error` |
| Make an array of tangents for a mesh that is not uploaded | `expected the error` |
| Write new tangents into the array before the graphics card has them | `a refused call changes the tangents` |
| Skip the graphics card if `mesh.tangents` is empty | `expected the error` |
| Read the arrays of an unloaded mesh | `a ray meets an unloaded mesh`, `an unloaded mesh has a box` |
| Stop at the first triangle that a ray hits | `wall between white and black` |
| Leave out the transform, the indices or the check for missing corners in the ray | `moved and stretched cube`, `the side with missing corners` |

After such a change build again, and undo it afterwards.

## What this does not check

- That new tangents arrive on the graphics card. No shader reads them yet.
- Lighting with the normals of generated meshes, for the same reason.
