# Verify the views of a 3D camera on Windows

This checks in a real window what a `Camera3D` shows: the defaults, the near and
far planes and the orthographic projection. The
[camera math scenario](camera-math.md) checks the same numbers without a window.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/camera-views/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/camera-views-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/camera_views.jai -import_dir modules -exe "$package/camera_views.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/camera_views.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern 'matched$|^PASS|Validation'
}
```

Expect four lines that end with `all 80000 pixels matched`, `PASS camera views`
and no validation message for each renderer. The
[fixture](../fixtures/camera_views.jai) compares every pixel with zero tolerance.

The window is 400 by 200. The camera is at (0, 0, 5) and looks at the origin,
because no target is given.

- **`default.bmp`** The program sets planes at 2 and 6 before it opens the window.
  The picture must show the default planes. With 45 degrees, one unit at distance `d` covers
  100 / tan(22.5°) / `d` = 241.42136 / `d` pixels. The blue square reaches 1.0355339
  units from the middle at distance 5, so it covers 50 pixels to each side. The
  orange square at distance 0.051 and the green one at 3990 are visible. The magenta
  ones at 0.049 and 4010 are not.
- **`clip-planes.bmp`** The first view begins with planes at 2 and 10. The
  program sets 3 and 4 while it is open. Orange at 2.1 and green at 9.9 stay
  visible, magenta at 1.9 and 10.1 does not. The second view uses 3 and 4 and shows
  blue at 3.5 only.
- **`orthographic.bmp`** With `fovy` 10, one unit covers 20 pixels at every
  distance. The green square at distance 5 and the orange one at 95 have edges of 40
  pixels. The blue square covers the larger red one behind it, although red was
  drawn later. The gold squares come from `draw_mesh_instanced` with `cull = true`, and
  one is cut by the right edge. The magenta one behind the camera is not visible.

- **`default-in-second-window.bmp`** The program closes the window, sets planes at 1
  and 2 and opens a second one. It must show the same picture as `default.bmp`.

The program also asks `get_world_to_screen` and `get_screen_to_world_ray` for the
size of the window and compares the answers with these pixels.

The ray of the orthographic camera shows where the near plane is. Two calls of
`init_window` that fail, one with a width of 0 and one while a window is open, must
leave it at 2. A window that opens and `close_window` must set it to 0.05.
