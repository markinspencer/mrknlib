# Verify the 3D shapes on Windows

This checks in a real window what the calls of the
[3D shapes guide](../../modules/mrknlib/shapes-3d.md) draw. The
[fixture](../fixtures/shapes_3d.jai) compares every picture with one that it
calculates from the corner points of the shapes.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/shapes-3d/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/shapes-3d-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/shapes_3d.jai -import_dir modules -exe "$package/shapes_3d.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/shapes_3d.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
}
```

On Vulkan, check that `VK_LAYER_KHRONOS_validation` loaded and reported no errors or warnings.
On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.

Expect `PASS 3D shapes` for each renderer.

## What the pictures must show

The window is 400 by 200 with 8 fields of 100 by 100. In each field stands one
shape, and one world unit covers one pixel at the distance of the shape. The camera
looks from 29 directions, among them straight from above, from below and from every
side, with and without perspective.

- **`solid-…`** The outline of a closed solid without dents is the convex hull of
  its corners. Every pixel inside must have the color of the shape and every pixel
  outside the background. A magenta triangle in the middle of each solid must stay
  hidden. It shows up if a face is missing or turned.
- **`sheer-…`** The same shapes in half transparent red. Each pixel must be mixed
  exactly once, so no inner side and no face may be drawn twice.
- **`outlines-…`** Each line must cover exactly the pixels between its two
  corners, one pixel wide. The pixel that holds an end belongs to the line or not
  depending on its direction, as in raylib. The fixture leaves it out, and
  [the scenario for 3D views](views-3d.md) checks it.
- **`corners-of-a-cube.bmp`** A cube of 49 units from the front is a closed square
  of 50 pixels per side, with all four corners.
- **`point-and-rays.bmp`** One unit covers 400 pixels, so the point of length
  0.1 covers 40. One ray leaves the picture, and a ray without a direction draws nothing.
- **`grid.bmp`** 10 cells of 15 units with darker lines through the middle. A
  grid of 1, 0 or -4 cells adds nothing outside these lines.
- **`sizes-without-a-picture.bmp`** and **`refusals.bmp`** Only the background. All
  magenta shapes with sizes of 0 or below must be accepted, and all calls with a wrong
  number must return their error text.

The fixture does not judge a pixel whose center is closer than 0.03 pixels to an
edge or lies where two lines cross. It paints over these pixels and stops if they are
more than 2% of the picture.

## Try a broken shape

In a disposable copy, change one number in `CUBE_FACES` in
`modules/mrknlib/shapes_3d.jai`, or swap `LEFT` and `RIGHT` in the first
`draw_cylinder`. The fixture must stop with `FAIL` and the first wrong pixel.
