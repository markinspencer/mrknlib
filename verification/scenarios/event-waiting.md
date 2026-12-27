# Verify event waiting on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and the [graphics setup](../../README.md#set-up-window-and-graphics-tools). Use a
connected desktop. Leave the mouse, the keyboard and the windows alone while the
[fixture](../fixtures/event_waiting.jai) runs, because any event ends a wait. Run it
from the project root in PowerShell.

```powershell
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    $folder = "build\event_waiting-$backend"
    .\tools\build-project.ps1 -Source verification\fixtures\event_waiting.jai -Backend $backend -OutputDirectory $folder
    & "$folder\event_waiting.exe"
    if ($LASTEXITCODE) { throw "Event waiting failed on $backend" }
}
```

Expect `PASS event waiting`, exit code `0` and no validation message. The fixture ends
itself with `FAIL` after 40 seconds, so a wait that never ends cannot hang the check.

A second thread counts the frames, presses F9 through Windows and closes the window.
The loop runs once with `begin_drawing` and once with `draw_frame`.

| Situation | Expected |
| --- | --- |
| First frame after `enable_event_waiting`, also after calling it twice | It does not wait |
| 1.5 seconds without an event | No frame is drawn |
| F9 is pressed and released | A few frames are drawn. The key counts as pressed once and released once. Then the loop waits again. |
| `get_frame_time` after a wait | It does not contain the wait |
| The close button | The loop ends within half a second, and later frames do not wait |
| `disable_event_waiting`, or a new window | Frames run without a pause. The first frame of the new window starts the renderer, so it has its own limit of five seconds. |
| No window, or a program that reads the events itself | `enable_event_waiting` returns `false` with a reason |

Remove the two folders this run created in `build/`.
