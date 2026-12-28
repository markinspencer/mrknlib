# Verify the flags of the renderer on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. Leave
the windows of the fixtures alone while they run. Start from the project root.

## Vertical sync and flags taken back

This uses the fixture [`window_flags.jai`](../fixtures/window_flags.jai).

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/window-flags/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_LOADER_DEBUG = 'layer'
$env:VK_APIDUMP_FLUSH = 'true'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    & .\tools\build-project.ps1 -Source verification\fixtures\window_flags.jai -OutputDirectory "build\window-flags-$backend" -Backend $backend
    if ($LASTEXITCODE) { throw 'Fixture build failed' }
    Push-Location "build\window-flags-$backend"
    & .\window_flags.exe > "$run\$backend.log" 2>&1
    $failed = $LASTEXITCODE
    Pop-Location
    if ($failed) { throw "Check $run\$backend.log" }
}
Select-String -Path "$run\*.log" -Pattern '^PASS|VUID|SYNC-HAZARD|Validation Error|Direct3D 12 (CORRUPTION|ERROR|WARNING)'
$last = ''
$modes = foreach ($found in Select-String -Path "$run\vulkan.log" -Pattern '^\s*presentMode:.*VK_PRESENT_MODE_(\w+)_KHR') {
    $mode = $found.Matches[0].Groups[1].Value
    if ($mode -ne $last) { $mode }
    $last = $mode
}
"$modes"
```

Expect `PASS window flags` for both backends and no message of the validation layer until the
programs exit. The debug layer of Direct3D 12 may print warning 820 about clear values. The loader
log names `VK_LAYER_KHRONOS_validation`.

The last line shows how the pictures reach the monitor, read from the Vulkan calls. Expect
`FIFO IMMEDIATE FIFO IMMEDIATE FIFO IMMEDIATE FIFO`. A driver without `IMMEDIATE` shows `MAILBOX`
there. `FIFO` waits for the monitor, the others do not.

| Check | Expected |
| --- | --- |
| Synchronization | On without a flag. Off after `clear_window_state(.VSYNC_HINT)`, before `init_window`, on an open window, after a resize and in later windows. On again after `set_window_state`, also during a frame. |
| Frame limit without synchronization | With limits of 250 and 1000 no frame is shorter than its share of a second. |
| Flags taken back without a window | Only the named flag is off in the next window. |
| `INTERLACED_HINT` | No line in the log, the usual picture |

After every change the fixture compares all pixels of the window with one mark in each corner.

## Smooth edges

The fixture [`smooth_edges.jai`](../fixtures/smooth_edges.jai) draws ten cells with known shapes. It
reads the window with `load_image_from_screen` and compares that with a capture of the real window.
A slanted edge must show one, two and three quarters of the color. The shares of all pixels together
must give the area of the shape. A straight edge at whole coordinates must stay sharp. Run this in the
same PowerShell.

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
foreach ($backend in 'vulkan', 'd3d12') {
    & .\tools\build-project.ps1 -Source verification\fixtures\smooth_edges.jai -OutputDirectory "build\smooth-edges-$backend" -Backend $backend
    if ($LASTEXITCODE) { throw 'Fixture build failed' }
    Push-Location "build\smooth-edges-$backend"
    & .\smooth_edges.exe > "$run\edges-$backend.log" 2>&1
    $failed = $LASTEXITCODE
    Pop-Location
    if ($failed) { throw "Check $run\edges-$backend.log" }
}
Select-String -Path "$run\edges-*.log" -Pattern '^PASS|VUID|SYNC-HAZARD|Validation Error|Direct3D 12 (CORRUPTION|ERROR|WARNING)'
```

Expect `PASS smooth edges` for both backends and no message of the validation layer. Warning 820
may appear.

| Check | Expected |
| --- | --- |
| Triangle, circle, turned texture, thin outline, clipped and half transparent triangle, own shader | Smooth edges and the right area |
| Two planes that cross in 3D | A smooth line where they meet |
| 3D lines with a shader and the edges of a model with and without one | Straight ones fill one row and leave the rows beside it black. Slanted ones have levels in between. The log says `Expecting 0`. If Direct3D 12 offers no narrow lines, the rows beside a line are exactly 64 of 255 and the log says `Expecting 64`. This happens before Windows 11 24H2 and with older drivers. |
| Straight rectangle, triangle in a render texture, half of it drawn with the own shader | No level in between |
| The same after refused calls, a new size, minimizing, a change of vertical sync, and in a second window | The same picture |
| `clear_window_state(.MSAA_4X_HINT)` without a window | The next window has steps again. |

### A graphics card without four samples

The profiles layer of the Vulkan SDK hides them, as the
[profile](../fixtures/no_samples/VP_MRKNLIB_no_samples.json) says.

```powershell
$profiles = (Resolve-Path verification\fixtures\no_samples).Path.Replace('\', '/')
"khronos_profiles.profile_dirs = $profiles", 'khronos_profiles.profile_name = VP_MRKNLIB_no_samples',
    'khronos_profiles.simulate_capabilities = SIMULATE_PROPERTIES_BIT' | Set-Content -Encoding ascii "$run\vk_layer_settings.txt"
$env:VK_LAYER_SETTINGS_PATH = (Resolve-Path "$run\vk_layer_settings.txt").Path
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_KHRONOS_profiles'
Push-Location build\smooth-edges-vulkan
& .\smooth_edges.exe without-samples > "$run\without-samples.log" 2>&1
$failed = $LASTEXITCODE
Pop-Location
Remove-Item Env:VK_LAYER_SETTINGS_PATH
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
if ($failed) { throw "Check $run\without-samples.log" }
```

Expect `PASS smooth edges` in the log. The window opens with steps. The fixture compares the line that
names the flag and keeps it out of the log.
Without the layer the fixture fails, because the graphics card has four samples.

## Transparent windows

The fixture [`transparent_window.jai`](../fixtures/transparent_window.jai) opens two plain windows in
the top left corner of the main monitor, one white and one dark, and a transparent window in front of
them. It reads the colors from the screen. `PrintWindow` cannot show them, because Windows adds the
desktop later. Keep other windows that always stay in front away from that corner.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    & .\tools\build-project.ps1 -Source verification\fixtures\transparent_window.jai -OutputDirectory "build\transparent-window-$backend" -Backend $backend
    if ($LASTEXITCODE) { throw 'Fixture build failed' }
    Push-Location "build\transparent-window-$backend"
    & .\transparent_window.exe > "$run\transparent-$backend.log" 2>&1
    $failed = $LASTEXITCODE
    Pop-Location
    if ($failed) { throw "Check $run\transparent-$backend.log" }
}
Select-String -Path "$run\transparent-*.log" -Pattern '^PASS|VUID|SYNC-HAZARD|Validation Error|Direct3D 12 (CORRUPTION|ERROR|WARNING)'
```

Expect `PASS transparent window` for both backends and no message of the validation layer. Warning
820 may appear.

| Check | Expected |
| --- | --- |
| Nothing drawn over `BLANK` | The colors of the windows behind |
| Alpha 128 as a rectangle, a triangle, a picture from a render texture, the same picture on a billboard, an own shader and a clear color | Half color, half of what is behind |
| Two such rectangles over each other | A quarter of what is behind |
| Opaque rectangle, 3D cube | Nothing of what is behind |
| `clear_background` a second time in a frame and inside a clip | Only the last color counts. |
| The same after a new size, a change of vertical sync, fullscreen, a new title, mouse passthrough, with and without a frame, and with four samples | The same picture, without remains of the frame or of an earlier picture |
| `load_image_from_screen` | Alpha 255, empty parts black |
| `clear_window_state(.WINDOW_TRANSPARENT)` without a window | The next window is solid. |

A driver without transparent windows cannot be simulated with the profiles layer.

## Measure the rate

A count of pictures depends on the computer, so it is no automatic check. On an RTX 2060 with a
60 Hz monitor a window of 400 by 300 showed 60 pictures per second with synchronization and about
8000 without, raylib 6.2 about 5500. Limits of 144, 500 and 1000 were held within one picture per
second.
