# Compare 2D drawing on Windows

Use one Windows x64 desktop at 100% scale. Start in a disposable
checkout with [Jacket, SDL3 and the graphics tools](../../README.md#set-up-window-and-graphics-tools).
Run the [renderer checks](renderers.md) first. Keep the same adapter
and resolution for the two builds. Start a fresh PowerShell session in
the repository root. These commands were tested with PowerShell 7.7.

## Capture both sets of frames

The compile option selects the renderer. Each drawing fixture checks
the device description and loaded runtime against the requested name.
Only [textures](../fixtures/textures.jai) and [targets](../fixtures/targets.jai)
also use the selected renderer to read GPU bytes. The ordinary examples
use the public module.

```powershell
$ErrorActionPreference = 'Stop'
$run = New-Item -ItemType Directory -Path "verification/runs/T-040/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:MRKN_D3D12_DEBUG = '1'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'
$captures = [ordered]@{
    rectangles = 3
    batching = 7
    camera = 4
    textures = 3
    sprites = 6
    shapes = 6
    effects = 5
    targets = 9
    text = 9
}
$exe = '.\build\drawing-check.exe'
foreach ($backend in 'vulkan', 'd3d12') {
    $out = New-Item -ItemType Directory -Path "$run\$backend"
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend > "$out\shaders.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $out\shaders.log" }
    foreach ($name in @('window', 'input', 'transforms', 'measure') + $captures.Keys) {
        $folder = New-Item -ItemType Directory -Path "$out\$name"
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe $exe - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "Build failed for $name on $backend" }
        $options = @()
        if ($captures.Contains($name)) { $options += $folder.FullName }
        $log = "$folder\scene.log"
        & $exe @options > $log 2>&1
        if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -Pattern '^PASS ')) { throw "Check $log" }
        if (!$captures.Contains($name)) { continue }
        $images = Get-ChildItem "$folder\*" -Include *.bmp, *.rgba
        if ($images.Count -ne $captures[$name]) { throw "Missing output in $folder" }
        if ($backend -eq 'd3d12') {
            foreach ($image in $images) {
                $reference = Get-FileHash -LiteralPath "$run\vulkan\$name\$($image.Name)"
                if ((Get-FileHash $image.FullName).Hash -ne $reference.Hash) { throw "Mismatch in $image" }
            }
        }
    }
}
```

Expect 48 client BMPs and four target readbacks per renderer. Require
an exact RGB match for every client pixel and an exact RGBA match for
every target texel. The fixture checks the expected values even if both
renderers produce the same wrong result. Inspect the images at the points
listed in each scenario below.

## Count draws at the native commands

Use the Vulkan API dump and count each `vkCmdDraw` up to the next
successful `vkQueuePresentKHR`. For Direct3D 12, use a graphics capture
or log each `DrawInstanced` call in a second disposable build. Record
the vertex count, instance count and first vertex at the native call.
Group the calls by successful `Present`. Check the instrumented captures
against the original ones. Compare both native counts with `frame_stats()`
where the fixture reports it.

| Scenario | Draws per presented frame | Check in the saved images |
| --- | --- | --- |
| [Rectangles](rectangles.md) | 1, 1, 0 | Off-center bounds, clipped edges and overlap |
| [Batching](batching.md) | 1, 1000, 5, 1, 1, 3, 0 | The 1,000-rectangle grid and the split match their references |
| [Camera](camera.md) | 1, 1, 1, 1 | Pick the zoomed and resized markers at their centers |
| [Textures](textures.md) | 0, 0, 0 | The three clear colors and all uploaded bytes |
| [Sprites](sprites.md) | 2, 7, 1, 5, 2, 1 | Atlas corners, alpha and queued release |
| [Shapes](shapes.md) | 13, 13, 8, 1, 1, 5 | Clipped lines, rings and transparent layers |
| [Effects](effects.md) | 3, 3, 8, 6, 2 | Parameter changes and the following plain sprite |
| [Targets](targets.md) | 13, 5, 10, 5, 2 | Corner colors, alpha, restored tint and viewport |
| [Text](text.md) | 0, 23, 32 frames of 3, 28, 32 frames of 5, 1, 5 | Baselines, accents, fallback and the 5 by 11 clipped cell |

Check the fifth batching frame for 6,000 vertices in one draw. In the
sixth frame, a capacity of two must split five rectangles into groups
of two, two and one. Expect 12, 12 and 6 vertices with one instance each.

## Verify resource retirement

Use the [Vulkan target trace](targets.md#compare-batches-and-check-gpu-lifetime)
to match each texture to the submission that uses it. On Direct3D 12,
trace the resource, queue submission, signal value, completed fence and
resource release. Record the last use before a resize or release. Match
the fence to the submission even when the GPU has already finished it.

Inspect both five-draw target frames. The caller resizes and releases
queued targets before submission. It then resizes or releases a submitted
target. The old handles must fail immediately. Keep the images, descriptors
and uploads valid through their last GPU use. Require a completed fence
before freeing or overwriting them. Check for repeated glyph uploads on
unchanged [text frames](text.md#verify-cache-reuse-and-retirement).

## Repeat the examples and failure checks

Turn off the API dump for interactive examples.

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
```

Run the [pointer example](../../README.md#run-the-pointer-example)
and [input checks](pointer.md) on both renderers. Compare the 64 by 40
rectangle before and after a resize, minimize and restore. Check the
two-click row and both exits. Repeat the [measurement checks](measure.md)
and inspect the [text example](../../README.md#draw-text) with the bundled font.

Repeat the [effect checks](effects.md) with both the tint and the
custom shader. For Direct3D 12, append `-Backend d3d12` to each shader
build and `- mrkn_backend=d3d12` to each Jai build. Use `build\dxil`
and `.dxil` instead of `build\shaders` and `.spv`. Keep the digest files
beside the shaders. In `Test-EffectFrames`, replace the Vulkan trace
parser with the [Direct3D 12 draw check](#count-draws-at-the-native-commands).
Keep the expected counts and the file comparisons.

Remove each effect shader in turn in the disposable
copy. Expect its name, the shader build command, zero draws in the failed
frame and two draws in the following plain frame. Restore the shader
after each check. Swap `rectangle.vert.dxil` and `sprite.vert.dxil`.
Run the rectangle fixture in a new process. Expect a diagnostic naming
the mismatched file and `defaults.sha256`. Rebuild and repeat the check.

Run the [3D camera fixture](camera3.md) with Vulkan. In a disposable
Direct3D 12 client, try a triangle in a 3D view before the next 2D frame.
Expect a diagnostic naming 3D and `mrkn_backend=vulkan`, no partial
presentation and a successful clear afterward.

Check both sets of logs for the adapter, format and enabled diagnostics.
Follow the [diagnostic checks](renderers.md#inspect-diagnostics). Record
any unavailable debug layers. Investigate warnings, errors, hazards,
unfinished fences and live objects. Keep commands, revision, logs,
captures and device details under `$run`. A timeout or missing artifact
leaves the check open. Stop only a hung fixture. Close the session to
clear the overrides.
