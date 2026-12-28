# Verify reading the window on Windows

The [fixture](../fixtures/reading_window.jai) draws pictures that differ in every
corner, reads the window and compares every pixel. Build and run it with the setup
from [textures](textures.md) with both renderers.

```powershell
$output = (New-Item -ItemType Directory "verification/runs/reading-window-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    & .\tools\build-project.ps1 -Source verification\fixtures\reading_window.jai -OutputDirectory "build\reading-window-$backend" -Backend $backend
    if ($LASTEXITCODE) { throw 'Fixture build failed' }
    $pictures = (New-Item -ItemType Directory "$output\$backend").FullName
    & ".\build\reading-window-$backend\reading_window.exe" $pictures
    if ($LASTEXITCODE) { throw 'Reading the window failed' }
}
```

Expect `PASS reading the window` for both, exit code 0 and no message from the validation
layers with synchronization checks on. The debug layer of Direct3D 12 may print warning 820
about clear values. The window fills the screen for a moment.

| Step | Expected result |
| --- | --- |
| No window, no frame yet, closed window, new window without a frame | An error and no file |
| The first frame | The top row comes first. Alpha is 255, although the background was cleared with alpha 100. |
| `first`, `resized` and `3d` | The picture, the PNG and the BMP equal the captured window in every pixel. |
| Inside a frame | The frame before. After `end_drawing` the new one. |
| A canceled and a discarded frame | The last shown frame stays. |
| A new size | The old picture until the next frame, then the new size |
| Fullscreen and back | The size of the monitor, then the size of the window |
| Minimized | The last shown frame, although the program goes on drawing |
| Behind another window | The new frame of the hidden window, nothing of the other one |
| `relative.png` | It lies in the folder of `init_window`, although the working directory has changed. |
| `picture.xyz`, no ending, no name | An error and no file |
| The renderer stops, as after an error | An error that says so, then the new frame |

## Check a refused presentation

With Vulkan, Windows refuses a presentation only by chance, so this needs a change in a
disposable copy. In `modules/mrknlib/vulkan/module.jai`, put this line before
`if accepted && readable show_frame_copy();`.

```jai
if rgba[0] == 77 { target.status = .OUT_OF_DATE; accepted = false; }
```

Show frames whose background has a red value of 10, 20, 77, 77, 30, 77 and 40, and
read the window after each one. Expect 10, 20, 20, 20, 30, 30 and 40.

## Check that other programs copy nothing

Run this fixture and [another one](../fixtures/minimized_targets.jai) with the
layer `VK_LAYER_LUNARG_api_dump`. Expect one `vkCmdCopyImage` for every shown frame
here and none in the other program. Only this program may create its swapchain with
`VK_IMAGE_USAGE_TRANSFER_SRC_BIT`.
