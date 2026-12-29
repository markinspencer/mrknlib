# Verify overlapping sounds on Windows

Use a connected Windows x64 desktop at 100% scale. In a fresh PowerShell
session, set up [Jacket and MSVC](../../README.md#build-the-standalone-consumer),
[SDL3 and the graphics tools](../../README.md#set-up-window-and-graphics-tools), and
Python 3.12 or newer. Start in the project root.
Run the whole procedure with `$backend = 'vulkan'`, then repeat with
`$backend = 'd3d12'` on the same revision.

The [fixture](../fixtures/playback.jai) first requests an unavailable
[audio driver](https://wiki.libsdl.org/SDL3/SDL_HINT_AUDIO_DRIVER).
It then directs playback to two [disk files](https://wiki.libsdl.org/SDL3/SDL_HINT_AUDIO_DISK_OUTPUT_FILE)
in its own process. Leave the physical output and volume settings alone.
Use the [optional audio checks](audio.md) for the Windows default device
and drawing while audio is unavailable.

## Build and generate three tones

```powershell
$ErrorActionPreference = 'Stop'
$backend = 'vulkan'
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/playback.jai -import_dir modules -exe build/playback.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Playback build failed' }
$root = (Get-Location).Path
$run = New-Item -ItemType Directory -Path "verification/runs/issue-36/$backend-$(Get-Date -Format yyyyMMdd-HHmmss)"
Push-Location $run.FullName
try {
    python "$root\verification\fixtures\playback.py" generate
    if ($LASTEXITCODE) { throw 'Tone generation failed' }
} finally {
    Pop-Location
}
```

The [generator](../fixtures/playback.py) writes original cosine waves
as signed 16-bit PCM with a peak of 8,192. Use a fresh folder each time.

| File | Channel | Frequency | Rate | Frames |
| --- | --- | ---: | ---: | ---: |
| `left.wav` | Left only | 441 Hz | 44,100 Hz | 441,000 |
| `right.wav` | Right only | 882 Hz | 44,100 Hz | 441,000 |
| `mono.wav` | Mono | 630 Hz | 22,050 Hz | 8,820 |

## Capture the output while drawing

Keep the 400 by 240 window visible until it closes. The fixture sends
a Space tap to its own window. If it hangs, stop only this fixture.
Save standard error separately so Windows PowerShell 5.1 can show SDL
diagnostics without stopping a successful run.

```powershell
$env:MRKN_D3D12_DEBUG = '1'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$log = Join-Path $run.FullName 'playback.log'
$diagnostics = Join-Path $run.FullName 'playback.err'
$options = @{
    ArgumentList = '"{0}"' -f $run.FullName
    RedirectStandardOutput = $log
    RedirectStandardError = $diagnostics
}
$player = Start-Process .\build\playback.exe @options -WindowStyle Hidden -Wait -PassThru
Get-Content -LiteralPath $diagnostics
if ($player.ExitCode -ne 0) { throw "Playback exited with $($player.ExitCode). Check $log" }
Select-String -LiteralPath $log -Pattern '^unavailable|^ERROR|^output |^Space|pixels matched|^Vulkan |^Direct3D 12 |^Loaded |^mix.raw|^PASS|^vkQueuePresentKHR|^vkDestroyInstance|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD'
Push-Location $run.FullName
try {
    python "$root\verification\fixtures\playback.py" check playback.log > samples.log
    if ($LASTEXITCODE) { throw 'Playback sample check failed' }
    Get-Content samples.log
} finally {
    Pop-Location
}
```

1. Look for the failure naming `mrknlib-missing`, then two reports of
   `output disk S16LE 44100 Hz 2 channels 1024 frames`. At each open,
   [SDL 3.4.22](https://github.com/libsdl-org/SDL/blob/release-3.4.22/src/audio/disk/SDL_diskaudio.c)
   labels the disk driver and file announcements `ERROR`. Investigate any
   other errors or warnings.
2. Inspect `before.bmp` and `after.bmp`. Expect a blue 64 by 40 rectangle
   at (100, 120), then an orange one at (300, 120) after one Space press.
   Both images must match all 96,000 pixels. Compare the two runs and
   [check each renderer](audio.md#check-the-renderer) for device identity,
   two successful presentations, validation and clean shutdown.
3. Expect `PASS playback controls` and `PASS playback samples`. The frame
   offsets around input and drawing must advance within the interval
   where both voices play at full volume. Require this overlap on
   each renderer. The frame offsets can differ between runs.

## Compare the samples

Check the reported peaks in `mix.raw` in this order. The fixture releases
the right clip during playback. Its voice must remain controllable.

| Action | Left | Right |
| --- | ---: | ---: |
| Open output | 0 | 0 |
| Play left | 8192 | 0 |
| Add right | 8192 | 8192 |
| Halve left | 4096 | 8192 |
| Set right to one quarter | 4096 | 2048 |
| Stop left | 0 | 2048 |
| Mute right | 0 | 0 |
| Restore right | 0 | 2048 |
| Stop right | 0 | 0 |
| Restart left and close while active | 8192 | 0 |

The fixture waits for at least 8,192 output frames per phase. The checker
finds each change in the samples and requires 4,096 frames per phase to
allow for buffering. It checks the waveform within one PCM unit for
rounding, exact silence, and continuous phase through volume changes.

In `reopen.raw`, expect at least 4,096 silent frames on each side of
17,640 frames of the 630 Hz tone. The released mono clip must last 400 ms
even after calls with a stale voice. Both channels must match throughout.
Every second frame is a sample of the file and must be right within one PCM unit, also at
the start and the end. The frames between them come from the filter, which looks 24 samples
of the file in each direction. Around the abrupt start and end it rings. Allow peaks up to 10,240
in the first and last 16 frames, 164 units until frame 48, and one unit from there on.

For an audio-only diagnosis, use a new run folder. Set `ArgumentList`
to `'"{0}" --audio-only' -f $run.FullName` and omit `playback.log` from the Python check.
Repeat the full run for input and drawing evidence.

Keep the files in the [run folder](../README.md#add-a-product-scenario).
Record the revision, Windows build, tools, drivers, commands, exit codes,
and any failures. Close the PowerShell session to clear the layer settings.
