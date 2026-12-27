# Verify window modes on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and the [graphics setup](../../README.md#set-up-window-and-graphics-tools). Use a
connected desktop with two monitors, because every check runs on each of them.
Leave the mouse, the keyboard and the windows alone while the fixtures run. They
check [sizes and modes](../fixtures/window_modes.jai),
[states and flags](../fixtures/window_states.jai) and
[monitors](../fixtures/window_monitors.jai) and share
[one scene](../fixtures/window_scene.jai). Run them from the project root in
PowerShell.

```powershell
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($fixture in 'window_modes', 'window_states', 'window_monitors') {
    foreach ($backend in 'vulkan', 'd3d12') {
        $folder = "build\$fixture-$backend"
        .\tools\build-project.ps1 -Source "verification\fixtures\$fixture.jai" -Backend $backend -OutputDirectory $folder
        Push-Location $folder
        try {
            & ".\$fixture.exe"
            if ($LASTEXITCODE) { throw "$fixture failed on $backend" }
        } finally {
            Pop-Location
        }
    }
}
```

Expect `PASS window modes on 2 monitors`, `PASS window states` and
`PASS window monitors`, exit code `0` and no validation message before a program
exits. The first mismatch prints `FAIL` and exits with code `1`.

Sizes, positions, states, the title and the focus are compared with
`GetWindowRect`, `GetClientRect`, `GetMonitorInfo`, `IsIconic`, `IsZoomed`,
`GetWindowText`, `IsWindowVisible`, `WindowFromPoint`, `GetForegroundWindow`,
`EnumDisplayMonitors`, `EnumDisplaySettings` and `GetDpiForWindow`.
After a change the fixture draws one mark in each corner of the window and compares
every pixel. It also places the mouse near the bottom right corner and expects that
position.

| Change | Expected |
| --- | --- |
| Fullscreen, borderless | The window is the whole monitor it was on. The next toggle returns it to the same place and size, or maximized. |
| From fullscreen to borderless and back, with toggles and flags | Exactly one of the two flags is on. `WINDOW_UNDECORATED` is on in borderless. |
| Maximized set or cleared in fullscreen | The window comes back maximized or in its old place. A minimized window stays minimized. |
| Maximize, restore | The work area of the monitor, then the old place and size |
| Minimize, restore | The old state, also from fullscreen. A minimized window reports no resize and keeps its size. |
| A window without height, pushed together from outside | The size it had before, no resize and no error from the frames. Then the old size and picture |
| Any change of size | `is_window_resized` is true in exactly one frame. In that frame a mouse that rests has its new position. |
| `set_window_size` | The new client size at the same corner, also from maximized and minimized. In fullscreen it applies after the return. |
| Size limits | A resize from outside stops at them. Fullscreen ignores them. |
| Toggle after `end_texture_mode` or during a frame | The next frame fills the window |
| Drawing after a toggle in the same frame, also when it came inside `begin_texture_mode` | The marks are in the new corners of that frame. The render texture keeps its size. |
| Toggle between `begin_scissor_mode` and `end_scissor_mode`, on Vulkan | The clip keeps its pixels |
| Toggle between `begin_mode_3d` and `end_mode_3d` | A square stays a square |
| `set_window_position` | The client area starts at that point, also from maximized and minimized. In fullscreen it applies after the return. |
| Each flag before `init_window`, set and cleared later | The window opens in that state and leaves it. A frame does not move the picture. |
| Title bar removed or added while the window is maximized, minimized, minimized out of maximized, hidden, fullscreen or borderless, in one call with `WINDOW_MAXIMIZED` or `WINDOW_MINIMIZED`, or right after `init_window` with `WINDOW_MAXIMIZED` | The window stays in its state, behind the window in front of it, without the focus and hidden if it was hidden. Maximized, the picture fills the work area, below the title bar if there is one. Afterwards the picture has the size and place from before. `is_window_resized` is true once if the size changed, else never. |
| Maximized without a title bar on the last monitor, minimized and restored, before the program was ever in front | The picture fills the work area of that monitor again, no resize. This needs a start from the background, for example from a script while another program is in front. |
| Hidden | Drawing goes on. Size, place and fullscreen changed meanwhile are there when the window appears. |
| Unfocused | The other window keeps the focus until `set_window_focused` |
| Opacity | The screen shows the mix with a white window behind it, for 1, 0.5 and 0 |
| Mouse passthrough | Windows finds another window at that point |
| Icons | Windows uses the image closest to its small and big icon size, with the right corners and colors |
| Maximized without `WINDOW_RESIZABLE` | `init_window` opens the window without it and names it in one log line. On an open window the call returns `false` with a reason and changes no flag. |
| Flags that count for the next `init_window` only | On an open window the call returns `false` with a reason and changes no flag. |
| Place, size and refresh rate of a monitor | The numbers of Windows. A number without a monitor gives `0` and `""`. |
| `set_window_monitor` | The window is centered in the work area, or starts at its corner when it is too large. In fullscreen it covers the new monitor and returns to its old place, also after restoring from maximized and for a window that lies on both monitors. Hidden and minimized it returns `false` and stays, also in fullscreen. |
| `set_clipboard_text` while another window holds the clipboard | `false` with a text that says so |
| No window, a wrong size or a null byte in the title | `false` with a reason and no change |

The monitor fixture prints the name and the size in millimeters of each monitor.
Compare them with the data that the monitors report themselves, in centimeters:

```powershell
Get-CimInstance -Namespace root\wmi WmiMonitorBasicDisplayParams | Select-Object MaxHorizontalImageSize, MaxVerticalImageSize
Get-CimInstance -Namespace root\wmi WmiMonitorID | ForEach-Object { -join [char[]] ($_.UserFriendlyName -ne 0) }
```

A turned monitor swaps the two sizes. Record the monitors with the revision and the
output. The [flags of the renderer](window-flags.md) have their own check. Look at the icon in the title bar and the taskbar once. Remove the six
folders this run created in `build/`.
