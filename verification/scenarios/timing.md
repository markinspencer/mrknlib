# Verify frame timing on Windows

Use a connected Windows x64 desktop at 100% display scale. For the real
pacing check, use the tested 60 Hz reference desktop setting, including
the ordinary 59.94 Hz mode. Keep the fixture window in the foreground.
Follow the Windows toolchain setup and the scope for the release under test.
[Toolchain setup](../../README.md#set-up-window-and-graphics-tools) · [R2 Vulkan checklist](release-2.md)

## Build the external example

Run from the library root. The example has no application assets.

```powershell
$library = $PWD.Path
$backend = 'vulkan'
$project = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("Timed sprite " + [guid]::NewGuid()))
Copy-Item "$library/examples/external/timing/*.jai" -Destination $project.FullName
Push-Location $project.FullName
try {
    & "$library/tools/build-project.ps1" -Source .\main.jai -Backend $backend -OutputDirectory .\example
    .\example\main.exe
    if ($LASTEXITCODE) { throw 'Timed example failed' }
} finally {
    Pop-Location
}
```

The gold sprite moves horizontally at 100 units per second. The window
shows whole elapsed milliseconds and recent FPS. Press Space to clear
the 30 FPS limit. Press it again to restore the limit. Minimize and
restore the window. Elapsed time includes the minimized interval.
Press Escape to close the example.

## Measure real pacing and presentation

Use the same external project and backend for both launches. Keep the window
on the same display and leave renderer diagnostics off during pacing
measurements. Give each backend a separate evidence directory.

```powershell
$run = New-Item -ItemType Directory -Path "$($project.FullName)/evidence"
& "$library/tools/build-project.ps1" -Source "$library/verification/fixtures/timing.jai" -Backend $backend -OutputDirectory "$($project.FullName)/native"
if ($LASTEXITCODE) { throw 'Timing build failed' }
$setup = New-Item -ItemType Directory -Path "$run/setup"
& "$($project.FullName)/native/timing.exe" mode $setup.FullName > "$setup/mode.log" 2>&1
if ($LASTEXITCODE) { throw 'See setup/mode.log' }
$modeText = Get-Content -LiteralPath "$setup/mode.log" -Raw
$refreshMatch = [regex]::Match($modeText, '(?m)^display_refresh_hz\s+([0-9]+(?:\.[0-9]+)?)\s+\(')
$refreshHz = 0.0
if (!$refreshMatch.Success -or ![double]::TryParse($refreshMatch.Groups[1].Value, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$refreshHz) -or $refreshHz -lt 59) {
    throw 'Use the 60 Hz reference display for pacing. Check display_refresh_hz in setup/mode.log.'
}
& "$($project.FullName)/native/timing.exe" real $run.FullName > "$run/real.log" 2>&1
if ($LASTEXITCODE) { throw 'See real.log' }
```

Inspect the blue client area in `real.bmp`. Confirm the renderer and display
refresh in the log and record the actual refresh rate. The real check compares
`get_time()` against Windows QueryPerformanceCounter over at least 200 ms with a 5 ms tolerance. After
three warmup frames, each phase logs nine intervals measured just after
successive ready frame starts. The public delta agrees within 2 ms.

The uncapped FIFO cadence needs enough headroom for the capped median to be
at least 25 ms slower. At 12 Hz, a roughly 83 ms uncapped interval leaves
only 17 ms before the 100 ms cap. The fixture's above-10-Hz guard alone
therefore cannot establish suitable headroom. The preflight checks only the
lower bound. Select and confirm the 60 Hz reference setting manually,
including 59.94 Hz where shown. The public limiter works independently of
this setup.
The slow-frame check also requires return within 45 ms after caller work
finishes.

The 10 FPS phase and its repeat with 60 ms of caller work produce intervals
of at least 98 ms and medians no greater than 125 ms. Both medians are at
least 25 ms slower than uncapped. The 170 ms slow frame returns within
45 ms of finishing the caller work. Clearing the cap brings the median
within 20 ms of its initial uncapped value and at least 25 ms below the
capped median.

Use a separate launch to record the native presentation settings. For
Vulkan, enable validation and the API dump layer before setting detailed
output. Use a disposable PowerShell session for the diagnostic settings.
[Renderer checks](renderers.md)

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'true'
& "$($project.FullName)/native/timing.exe" mode $run.FullName > "$run/mode.log" 2>&1
if ($LASTEXITCODE) { throw 'See mode.log' }
Select-String -Path "$run/mode.log" -Pattern 'presentMode|vkQueuePresentKHR|^PASS'
```

Expect `VK_PRESENT_MODE_FIFO_KHR` in the Vulkan swapchain create info and a
successful presentation. Inspect `mode.bmp` and check the full diagnostic
log. Remove the diagnostic environment settings before running another
pacing sample. For Direct3D 12, run the same functional and pixel checks
with the Direct3D 12 build. Its present call uses sync interval 1 and flags 0.
[Direct3D 12 diagnostics](renderers.md)

## Control the clock and inspect both labels

Stage a separate source copy outside the checkout. This build substitutes
a prescribed monotonic clock and models the elapsed time of a wait. It
can also return a failure from the real presentation boundary. Normal
window ownership and rendering still run. The controlled caller uses the
timed sprite example's update and drawing code. `get_time()` returns the
clock of Jai's `Basic` and is not controlled here. The real check above
measures it.

```powershell
$stage = Join-Path $env:TEMP ("Timing control " + [guid]::NewGuid())
& "$library/verification/fixtures/timing/stage.ps1" -Project $stage
& "$stage/tools/build-project.ps1" -Source "$stage/verification/fixtures/timing/controlled.jai" -Backend $backend -OutputDirectory "$stage/build/package"
& "$stage/build/package/controlled.exe" $run.FullName > "$run/controlled.log" 2>&1
if ($LASTEXITCODE) { throw 'See controlled.log' }
```

Times below count on the prescribed clock from the moment the window
opened. Use a 1 ns tolerance for them and a 0.000001-unit tolerance for
position. Expect exact integer FPS and exact RGB pixels.

- Start at x=20 and expect x=30 after ten 10 ms updates or five 20 ms
  updates. Check that `100-fps.bmp` and `50-fps.bmp` show the same sprite
  at x=30 and the corresponding FPS labels. The label pixels are those of
  raylib's `ImageText` at size 10, drawn twice as large. Starting at
  x=299.5, both update sequences wrap to x=29.5.
- The first ready frame gives zero delta. One presentation gives zero
  FPS. The first 20 ms interval produces 91 FPS while the previous
  10 ms intervals age out.
- Minimize during an active frame, try begin while minimized, restore,
  cancel, discard an open effect, and reject a presentation. The render size
  stays 320 by 144 while minimized. Check that
  none of these calls waits and only successful presentations enter the
  FPS window. The recovery frame gives 25 FPS from two intervals
  spanning 80 ms. Inspect `recovered.bmp`.
- Close and reopen. Verify zero initial delta and FPS and no initial cap.
  An interval of 16 ms gives 63 FPS because a half tie rounds up.
- At 10 FPS, prescribe 60 ms of caller work and 20 ms of presentation.
  The frame ends at 100 ms. A slow frame with 170 ms of caller work
  and 20 ms of presentation ends 190 ms later. Clear the cap with a
  negative value and check that the next frame uses only its 20 ms of
  presentation time.

Keep the exact commands, logs, and images. Build the normal example and
benchmark with the original library sources.
