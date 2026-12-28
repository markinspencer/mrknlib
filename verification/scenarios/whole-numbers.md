# Verify whole numbers in public calls on Windows

Use a Windows x64 desktop at 100% scale. Follow the
[Jacket and graphics setup](../../README.md#set-up-window-and-graphics-tools)
and run the commands from the repository root.

```powershell
$ErrorActionPreference = 'Stop'
$run = New-Item -ItemType Directory -Force "verification/runs/whole-numbers/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_LOADER_DEBUG = 'layer'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
    if ($LASTEXITCODE) { throw 'Shader build failed' }
    jaic verification/fixtures/whole_numbers.jai -import_dir modules -exe build/whole-numbers.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw 'Fixture build failed' }
    $log = Join-Path $run.FullName "$backend.log"
    & { $ErrorActionPreference = 'Continue'; .\build\whole-numbers.exe $run.FullName > $log 2>&1 }
    if ($LASTEXITCODE) { throw "Check $log" }
    Select-String -LiteralPath $log -Pattern '^PASS|pixels matched|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
}
```

On Vulkan, check that `VK_LAYER_KHRONOS_validation` loaded and reported no errors or warnings.
On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.

Expect all 38,400 pixels of `whole-numbers.bmp` to match and `PASS whole numbers`
on both renderers.

[The fixture](../fixtures/whole_numbers.jai) must compile before it can run. That
alone shows which numbers the calls accept.

| Part of the picture | What it shows |
| --- | --- |
| Six columns at the top | The same drawing with literals, `s32`, `s64`, both mixes of them and `xx` of a `float32`. Rows 0 to 31 draw into a render texture, rows 32 to 63 into an image. The rectangle starts at (-4, -3) |
| Orange square | `get_screen_width() / 2 - size / 2` |
| Ten columns below | `for 0..9` with `it * CELL` as a position |
| Column at x 100 | 19 ways to call `draw_texture`, with and without a tint, with whole numbers, `xx`, `Vector2` and rectangles |
| Green stripe, white line | A rectangle and a line from one side of the window to the other, with edges at 4,294,967,296 |
| Orange stripe | A clip that starts at -4,294,967,296 and ends at 100 |
| Empty rows 132 to 159 | 14 calls at 4,294,967,296 and a little more. A position cut to 32 bits would show them in magenta |

Before it draws, the fixture calls the library with sizes, positions, angles and
indexes past 32 bits. A size that is too large must return the error of its call.
A position must leave an image unchanged.
