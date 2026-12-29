# Verify pictures in the middle of a frame on Windows

This checks in a real window what `swap_screen_buffer` shows and what changes with the switch
`CUSTOM_FRAME_CONTROL`. The [guide](../../modules/mrknlib/frames.md#show-a-picture-in-the-middle-of-a-frame)
explains both. After each step the fixtures capture the window from outside of the program and compare every pixel
with zero tolerance.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/frame-control/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_LOADER_DEBUG = 'layer'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($fixture in 'swap_screen_buffer', 'own_frame_control') {
        $output = New-Item -ItemType Directory "$run/$fixture-$backend"
        $package = "build/$fixture-$backend"
        powershell.exe -NoProfile -File tools/build-project.ps1 -Source "verification/fixtures/$fixture.jai" -Backend $backend -OutputDirectory $package
        if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
        & "$package/$fixture.exe" $output.FullName > "$output/scene.log" 2>&1
        if ($LASTEXITCODE) { throw "Check $output/scene.log" }
        Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|matched$|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
    }
}
```

On Vulkan, check that `VK_LAYER_KHRONOS_validation` loaded and reported no errors or warnings.
On Direct3D 12, check for `Direct3D 12 debug layer enabled.`

## Pictures in a normal frame

Expect 29 matches on each renderer and `PASS swap in a frame` from the
[fixture](../fixtures/swap_screen_buffer.jai). `load_image_from_screen` must return the same pixels each time.

| Picture | Expected result |
| --- | --- |
| `first-of-pass-0` to `second-of-pass-2` | Three passes of a loop show two pictures each, the first with `swap_screen_buffer` and the second with `end_drawing`. The second starts empty, so nothing of the first is left. |
| `shown-once`, `swapped-again`, `end-with-nothing-new`, `swapped-outside-a-frame` | Without a new drawing the window keeps its picture. |
| `nothing-drawn-at-all`, `only-cleared-after-the-swap` | A frame without a drawing is black. `clear_background` alone is a new picture. |
| `open-modes-before`, `open-modes-after` | A 2D camera, a clip and `.ADDITIVE` go on after the call. |
| `open-view-before`, `open-view-after` | A 3D view goes on with fresh depth. A square at 200 shows where one at 100 was before. |
| `open-stereo-mode-before`, `open-stereo-mode-after` | Both eyes go on. |
| `textures-before`, `textures-after` | A render texture and a texture change between the two pictures. The first keeps the old pixels, the second has the new ones. |
| `before-a-target-alone`, `a-target-alone`, `the-target-was-drawn` | After the call the frame draws only into a render texture. The window keeps its picture, and the render texture has its new one. |

The fixture also waits 50 milliseconds before and after a swap. `get_frame_time` must contain both. In a frame of `begin_frame`,
between `begin_texture_mode` and `end_texture_mode` and before `init_window` the call must return its error.

## Own frame control

Expect 9 matches on each renderer and `PASS own frame control` from the [fixture](../fixtures/own_frame_control.jai),
which imports the module with the switch.

| Picture | Expected result |
| --- | --- |
| `swapped`, `ended-but-not-swapped`, `ended-twice-but-not-swapped`, `both-drawings` | The window changes only with `swap_screen_buffer`. Drawings of two frames add up until then. |
| `swapped-again`, `swapped-before-the-end`, `nothing-new-after-the-end` | Without a new drawing the window keeps its picture. |
| `discarded` | A frame that ends with an open mode is thrown away. |
| `restored` | The window shows the next frame after it was minimized. |

Ten frames with `set_target_fps(2)` must take less than two seconds. `get_frame_time` and `get_fps` stay 0. A new size of the window
must not be known before `poll_input_events`. While the window is minimized for 0.4 seconds, a loop must get through less
than 100 calls of `poll_input_events`.

## Check that the scenes catch mistakes

In a disposable copy of `modules`, change one of these at a time. The named picture or check must fail.

| Change | What fails |
| --- | --- |
| Show an empty picture when nothing is new | `swapped-again` |
| Forget the first picture's end, so that `clear_background` alone counts as nothing new | `only-cleared-after-the-swap` |
| Go on with a new drawing state after the swap | `second-of-pass-0` |
| Leave out `show_to_both_eyes` in `swap_screen_buffer` | `open-stereo-mode-before` |
| Measure the frame time at each swap | The check of `get_frame_time` |
| Leave out the check for an open render texture | The refused call returns `true` |
| Show the picture in `end_drawing` with the switch | `ended-but-not-swapped` |
| Read the events in `end_drawing` with the switch | The check of the new size |
| Do not rest in `poll_input_events` while the window is minimized | The count of the calls |
| Treat a frame that waits for its swap like none | `swapped` |
