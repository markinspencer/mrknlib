# Replay the Release 1 examples on Windows

Use the [observed results](../reference/release-1.md) and [RGB hashes](../reference/release-1-rgb.tsv)
to compare a new caller with Release 1. Run each version against its own module,
shaders, and assets. Match the inputs and settings before comparing outputs.

## Export Release 1

Start in the current checkout in PowerShell 7 with the x64 MSVC tools set up.
Use a connected Windows desktop at 100% scale.

```powershell
$ErrorActionPreference = 'Stop'
$revision = '761be0835c0f784cf1ea2663028c60ae75ad6a67'
$run = (New-Item -ItemType Directory "verification\runs\issue-55\replay-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$src = (New-Item -ItemType Directory "$run\Release 1").FullName
git archive --format=tar -o "$run\r1.tar" $revision
if ($LASTEXITCODE) { throw 'Release 1 export failed' }
tar -xf "$run\r1.tar" -C $src
if ($LASTEXITCODE) { throw 'Release 1 extraction failed' }
Set-Location -LiteralPath $src
```

Use the exported `README.md` for Jacket, SDL3, and Vulkan setup. Keep the
matching x64 `SDL3.dll` beside each graphical executable. Follow the exported
`verification/scenarios/consumer.md` in separate copies for the standalone import.
Return to `$src`. Use Python 3.12 or later for the disk audio fixture.

```powershell
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:SDL_WINDOW_ACTIVATE_WHEN_RAISED = '0'
$env:SDL_MOUSE_AUTO_CAPTURE = '0'
$env:SDL_AUDIO_DRIVER = 'disk'
$env:MRKN_D3D12_DEBUG = '1'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
Push-Location $run
try {
    python "$src\verification\fixtures\playback.py" generate
    if ($LASTEXITCODE) { throw 'Tone generation failed' }
} finally {
    Pop-Location
}
```

## Run each example

Run the following block from `$src`. Repeat with `$backend = 'd3d12'`.
Keep one log per program. Save the [client images](#capture-the-same-inputs)
before closing each window. The sound example uses the generated `left.wav`.

```powershell
$backend = 'vulkan'
$out = (New-Item -ItemType Directory "$run\$backend").FullName
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
$names = 'consumer', 'pointer', 'camera', 'shapes', 'texture', 'sprites', 'effects'
$names += 'targets', 'measure', 'text', 'camera3', 'mesh', 'model', 'sound'
foreach ($name in $names) {
    $exe = "$src\build\$name-$backend.exe"
    jaic "examples/$name.jai" -import_dir modules -exe $exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Build failed for $name" }
    if ($name -eq 'sprites') {
        Push-Location $out
        try {
            & $exe > missing.log 2>&1
            if ($LASTEXITCODE -ne 1 -or !(Select-String -Path missing.log -SimpleMatch 'verification/fixtures/texture.bmp')) {
                throw 'Expected the missing atlas diagnostic'
            }
        } finally {
            Pop-Location
        }
    }
    $options = @()
    if ($name -eq 'sound') {
        $env:SDL_AUDIO_DISK_OUTPUT_FILE = "$out\idle.raw"
        $options = @("$run\left.wav")
    }
    & $exe @options > "$out\$name.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $out\$name.log" }
}
```

Repeat the sound launch with a nonexistent WAV and a fresh `no-file.raw` path.
For a separate run with `left.wav`, set `SDL_AUDIO_DRIVER` to `mrknlib-missing`.
Restore `disk` before the next launch. Log both failures and capture the idle pads.

## Capture the same inputs

Capture the client area only, with (0, 0) at the top left. Release 1's
`verification/fixtures/capture/module.jai` uses `PrintWindow` with
`PW_CLIENTONLY | PW_RENDERFULLCONTENT`. Match each owned window by title
and process ID. Wait for the expected pixels after each action.
A timeout or a stretched copy of an earlier frame fails the comparison.

1. For `pointer`, save one image per action below. Start at 640 by 360.
   Resize to 800 by 480 and repeat. Minimize, restore, and repeat at that size.
   Add (160, 120) to steps 1 through 11 in both larger runs.
   Keep step 12 at (8, 7). Expect one color change per left press.
2. For `camera`, move to (320, 180). Leave the other examples at their
   initial settings. Save the initial image of each drawing example.
3. For `targets`, `text`, `camera3`, `mesh`, and `model`, capture again at
   800 by 480. Minimize and restore. Require the same RGB after restoration.
   Use the resize checks in the exported `verification/scenarios/windows.md`.
4. Close each window. Check the exit code and logs against
   the [results](../reference/release-1.md).
   Compare the decoded RGB in top-to-bottom rows, three bytes per pixel,
   without alpha, headers, or padding. The manifest uses SHA-256 of these bytes.

| Step | Action | Center at 640 by 360 | Fill |
| --- | --- | --- | --- |
| 1, 2 | Move twice | (120, 90), (470, 255) | Blue |
| 3 | Press left | (470, 255) | Orange |
| 4, 5, 6 | Drag | (295, 151), (212, 111), (379, 213) | Orange |
| 7, 8 | Release, move | (379, 213), (191, 162) | Orange |
| 9, 10 | Press left, release | (191, 162) | Blue |
| 11, 12 | Move to the edge | (84, 245), (8, 7) | Blue |

## Check skipped frames and native work

Run these fixtures after each example block with the same `$backend` and `$out`.
The first fixture runs from its output folder. The second needs the shaders in `$src`.

```powershell
$frames = (New-Item -ItemType Directory "$out\frames").FullName
jaic verification/fixtures/frames.jai -import_dir modules -exe build/frames.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Frame build failed' }
Push-Location $frames
try {
    & "$src\build\frames.exe" $backend > frames.log 2>&1
    if ($LASTEXITCODE) { throw 'Frame check failed' }
} finally {
    Pop-Location
}
jaic verification/fixtures/instances.jai -import_dir modules -exe build/instances.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Instance build failed' }
.\build\instances.exe $out > "$out\instances.log" 2>&1
if ($LASTEXITCODE) { throw 'Instance check failed' }
```

Export a fresh copy for tracing. Run at the initial sizes.
For `pointer`, repeat steps 1 through 3. Keep the original builds and captures
for comparison. Use the exported `verification/scenarios/geometry.md` for native
draw counts and `frames.md` in the same folder for the suspension intervals.

- For Vulkan, add `VK_LAYER_LUNARG_api_dump` after validation in `VK_INSTANCE_LAYERS`,
  separated by a semicolon. Set `VK_APIDUMP_DETAILED` and `VK_APIDUMP_FLUSH` to `true`.
  Count `vkCmdDraw` and `vkCmdDrawIndexed` up to each successful `vkQueuePresentKHR`.
- For Direct3D 12, copy `modules` to a separate folder. Log the arguments at both
  `DrawInstanced` and both `DrawIndexedInstanced` sites in `mrknlib/d3d12/module.jai`.
  Log `ExecuteCommandLists` and the result of `Present`. Rebuild with `-import_dir`
  pointing at the copy. Count draws through each successful `Present`.
- Match traced images to the originals. Compare vertex or index counts and
  instance counts in order. Check for successful work before and after each
  suspension. Require zero Vulkan acquisitions and no submissions or
  presentations on either renderer during each suspension.

Keep logs, captures, and audio in the local run folder. Record unavailable
diagnostics. Investigate warnings, failed presentations, and incomplete shutdown.
Close the session to clear the environment overrides.
