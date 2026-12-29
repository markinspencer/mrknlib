# Verify optional audio on Windows

Use a connected Windows x64 desktop at 100% scale and a working default playback
device. Start a fresh PowerShell session without `SDL_AUDIO_DRIVER`.
Set up [Jacket and MSVC](../../README.md#build-the-standalone-consumer),
[SDL3 and the graphics tools](../../README.md#set-up-window-and-graphics-tools),
and Python 3.12 or newer. Run these commands from the project root.
Run the whole procedure with `$backend = 'vulkan'`, then repeat with
`$backend = 'd3d12'` on the same revision.

## Check the decoded samples

The [generator](../fixtures/audio.py) writes original sample values with
Python's `wave` module. Use a new folder for every run. The
[decoder check](../fixtures/wave.jai) reads the files in that folder.

```powershell
$ErrorActionPreference = 'Stop'
$backend = 'vulkan'
New-Item -ItemType Directory -Path build -Force | Out-Null
jaic verification/fixtures/wave.jai -import_dir modules -exe build/wave.exe
if ($LASTEXITCODE) { throw 'WAV check build failed' }
$root = (Get-Location).Path
$run = New-Item -ItemType Directory -Path "verification/runs/issue-35/$backend-$(Get-Date -Format yyyyMMdd-HHmmss)"
Push-Location $run.FullName
try {
    python "$root\verification\fixtures\audio.py"
    if ($LASTEXITCODE) { throw 'WAV generation failed' }
    & { $ErrorActionPreference = 'Continue'; & "$root\build\wave.exe" > wave.log 2>&1 }
    if ($LASTEXITCODE) { throw 'Check wave.log' }
    Get-Content wave.log
} finally {
    Pop-Location
}
```

Expect `PASS WAV samples and boundaries`. Compare the frame counts and
sample rates below. Stereo samples stay in left, right order. The check also builds small
files in memory for every encoding, for ADPCM blocks, for unusual chunks and for wrong sizes.
A chunk with an odd size needs a filler byte, and some programs leave it out. The check mixes
both kinds, also where the first bytes behind a missing filler look like another chunk.
The [guide](../../modules/mrknlib/waves.md#load-a-file) lists what must load. Every other wrong
size and other bytes behind the samples must give an error. The expected samples follow from
the definition of each encoding. Float samples become 16 bits as in raylib, so 0.5 gives 16383.

| File | Frames | Rate | Signed 16-bit input |
| --- | ---: | ---: | --- |
| `pcm-mono.wav` | 4 | 8,000 Hz | -32768, -1, 0, 32767 |
| `pcm-stereo.wav` | 3 | 44,100 Hz | (-32768, 32767), (-1, 0), (8192, -16384) |

## Draw without output and retry

Run the [public API check](../fixtures/audio.jai) in the same session.
Keep its window visible and at its original size until it closes.
The check sends a Space tap to its own SDL window.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/audio.jai -import_dir modules -exe build/audio.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Audio check build failed' }

$env:MRKN_D3D12_DEBUG = '1'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$log = Join-Path $run.FullName 'audio.log'
& { $ErrorActionPreference = 'Continue'; .\build\audio.exe $run.FullName > $log 2>&1 }
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^unavailable|^rejected|^Space|pixels matched|^Vulkan |^Direct3D 12 |^Loaded |^default output|\.wav |^PASS|^vkQueuePresentKHR|^vkDestroyInstance|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD'
```

1. Look for two audio failures naming `mrknlib-missing`, one before
   opening the window and one after the first presentation. The check
   selects an [unavailable SDL driver](https://wiki.libsdl.org/SDL3/SDL_HINT_AUDIO_DRIVER)
   in this process only. Loading a sound while output is closed must fail.
2. Inspect both client images in `$run`. Each must match all 96,000
   pixels on a background of RGB (17, 24, 39). In `before.bmp`, look for a
   blue rectangle (56, 189, 248) centered at (100, 120). After one Space
   press, `after.bmp` must contain only the orange rectangle (251, 146, 60)
   centered at (300, 120). Both rectangles measure 64 by 40 pixels.
3. Check the [renderer diagnostics](#check-the-renderer) for both runs.
4. After the [driver reset](https://wiki.libsdl.org/SDL3/SDL_ResetHint),
   expect the Windows audio driver and default device format. Check the
   mono and stereo metadata against the table. The duplicate open must
   leave the first clip usable. Look for separate errors for invalid text,
   a file with GSM samples, the stereo file missing its final byte, and a missing file.
5. Expect the real output driver again after closing twice and reopening.
   An old clip handle must fail to release the replacement. The replacement
   must survive window shutdown. Expect `PASS optional audio` and exit
   code `0`. No sound plays during this check.

## Check the renderer

Expect the selected renderer, the adapter, a UNORM format and a 400 by 240
swapchain. The [fixture check](../fixtures/renderer_check.jai) requires
the selected runtime DLL. Compare each image with the same frame from
the other renderer. Require identical RGB values for every pixel.

- On Vulkan, require two successful `vkQueuePresentKHR` calls, active
  synchronization and object lifetime validation, and `vkDestroyInstance`.
- On Direct3D 12, check for two completed submissions, a shutdown fence
  of `2/2` and zero device references. Follow the
  [diagnostic checks](renderers.md#inspect-diagnostics) and record any
  unavailable debug layer.

Investigate warnings and errors.
Keep the logs, generated files, and images in the [run folder](../README.md#add-a-product-scenario).
Record the revision, Windows build, tools, drivers, commands, and exit codes.
A missing device, timeout, failed capture, or missing Vulkan validation leaves the
check incomplete. If the check hangs, stop only the fixture. Close the
PowerShell session to clear the layer settings.
