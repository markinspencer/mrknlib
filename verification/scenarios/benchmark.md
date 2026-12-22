# Measure mesh submission and frame time on Windows

Use a connected Windows x64 desktop at 100% display scale. Follow the
[compiler setup](../../README.md#build-the-standalone-consumer) and
[graphics setup](../../README.md#set-up-window-and-graphics-tools).
Use Python 3.12 or newer for the [report](../benchmark.py).
Run these steps from a clean checkout in one fresh PowerShell session.

## Build the reference and record the host

Record the revision, tool versions and build commands. Keep the
[fixture](../fixtures/benchmark.jai) visible at 800 by 600 until it
closes. Use the same display, refresh rate and power settings on repeats.

```powershell
$run = New-Item -ItemType Directory -Path "verification/runs/T-032/$(Get-Date -Format yyyyMMdd-HHmmss)"
Get-CimInstance Win32_OperatingSystem | Format-List Caption,Version,OSArchitecture
$env:PROCESSOR_ARCHITECTURE
Get-CimInstance Win32_Processor | Format-List Name,NumberOfCores,NumberOfLogicalProcessors
Get-CimInstance Win32_VideoController | Format-List Name,DriverVersion,CurrentHorizontalResolution,CurrentVerticalResolution,CurrentRefreshRate
powercfg.exe /getactivescheme
jaic --version
python --version
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/benchmark.jai -import_dir modules -o -exe build/benchmark.exe
if ($LASTEXITCODE) { throw 'Benchmark build failed' }
```

With Jacket 0.47.0, `-o` uses LLVM O2 without runtime checks or stack
traces. Use this same executable for image checks, traces and timing.

## Check the six views

```powershell
$env:VK_LOADER_LAYERS_DISABLE = $null
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
.\build\benchmark.exe check $run.FullName > "$run\check.log" 2>&1
if ($LASTEXITCODE) { throw "Check $run\check.log" }
Get-Content "$run\check.log"
```

Expect the Vulkan device and format, seed 173, six exact RGB matches
of 480,000 pixels each and `PASS benchmark check`. Confirm active
synchronization and object lifetime validation. Investigate any
warning, error or hazard before timing.

Open `100-full.bmp`, `100-sparse.bmp` and both files for each larger
size. The [scene](../fixtures/benchmark_scene.jai) uses one indexed
quad and one 2 by 2 texture. Each object has a fixed transform and
opaque tint. Count pixels from zero at the top left.

| Objects | Grid | Cell in pixels | Quad side in pixels | Visible full | Visible sparse | Mesh calls and native draws each |
| --- | --- | --- | --- | --- | --- | --- |
| 100 | 10 × 10 | 80 × 60 | 40 | 100 | 10 | 100 |
| 1,000 | 40 × 25 | 20 × 24 | 12 | 1,000 | 100 | 1,000 |
| 10,000 | 100 × 100 | 8 × 6 | 4 | 10,000 | 1,000 | 10,000 |

The camera looks down negative Z with a 90-degree vertical field.
At Z = -300 each world unit spans one pixel. In full view each square
sits in the center of its cell. In `100-full.bmp` the first covers
columns 20 to 59 and rows 10 to 49. Expect RGB (0, 116, 161) at
(20, 10) and (156, 116, 0) at (40, 10).

In sparse view the eye and target move right by 720 units. The last
80 columns of the full image must match the first 80 columns of
the sparse image. Expect background (17, 24, 39) everywhere else.
The visible counts follow from this geometry. The reference submits
even the objects outside the view.

## Confirm presentation and draw counts

Trace only the `100 full` frame. The other modes can generate large
API dumps. Keep the layers enabled for the failure check below.

```powershell
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
$trace = Join-Path $run.FullName 'trace.log'
.\build\benchmark.exe trace > $trace 2>&1
if ($LASTEXITCODE) { throw "Check $trace" }
Select-String -LiteralPath $trace -Pattern '^Vulkan |^100 full|^\s+presentMode:|^vkQueue|^vkDestroyInstance|^PASS|VUID|SYNC-HAZARD'
(Select-String -LiteralPath $trace -Pattern '^vkCmdDrawIndexed\(').Count
```

Check `vkCreateSwapchainKHR` for `VK_PRESENT_MODE_FIFO_KHR` at
800 by 600. Match the renderer to `check.log`. Expect 100 indexed
draws of six indices and one instance each. Check two successful
`vkQueueSubmit` calls, one for the initial texture upload and one
for the frame. Confirm one successful `vkQueuePresentKHR` and clean
shutdown. Check validation again.

## Measure without tracing

The fixture rejects an explicit layer list during timing. Leave
validation enabled for this check. Expect exit 1 and
`clear VK_INSTANCE_LAYERS before timing`. Then disable all layers
and inspect the loader output on a single frame.

```powershell
.\build\benchmark.exe time
if ($LASTEXITCODE -ne 1) { throw 'Expected rejection with layers enabled' }
$env:VK_INSTANCE_LAYERS = $null
$env:VK_APIDUMP_DETAILED = $null
$env:VK_APIDUMP_FLUSH = $null
$env:VK_LAYER_VALIDATE_SYNC = $null
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = $null
$env:VK_LOADER_LAYERS_DISABLE = '~all~'
$env:VK_LOADER_DEBUG = 'layer'
.\build\benchmark.exe trace > "$run\loader.log" 2>&1
$env:VK_LOADER_DEBUG = $null
if ($LASTEXITCODE) { throw "Check $run\loader.log" }
Get-Content "$run\loader.log" -Tail 20
```

Expect the application, loader and driver in the instance and device
call stacks with no intervening layers. The loader can warn about
layers that it disabled. Confirm the same device and format as before.
Pause other workloads, including compilations and captures. Turn off
overlays. Run the timing command without loader diagnostics.

```powershell
$csv = Join-Path $run.FullName 'samples.csv'
.\build\benchmark.exe time | Set-Content -LiteralPath $csv -Encoding UTF8
if ($LASTEXITCODE) { throw "Timing failed. Check $csv" }
python verification/benchmark.py $csv | Tee-Object -FilePath "$run\summary.txt"
if ($LASTEXITCODE) { throw "Invalid run. Check $csv" }
```

The fixture writes the CSV after all measurements. Each of three rounds
visits all six cases. Rounds 1 and 3 use increasing counts, full then
sparse. Round 2 reverses the entire order. Each case holds the camera
fixed for 15 warm-up frames followed by 90 measured frames.

## Read the report

Keep all 1,620 measured frames, including outliers. The report checks
the order, IDs, settings, counts and time intervals. Match the renderer
and counter frequency across runs. For each frame, `submissions` counts
successful `draw_mesh` calls. `native_draws` comes from `frame_stats()`.
Queue submissions appear separately in the trace.

- `submission_ticks` measures elapsed CPU time to queue the scene in
  mrknlib from just before `begin_3d` through `end_3d`. It includes
  the object loop, checks and call counting.
- `frame_ticks` runs from just before `begin_frame` through `end_frame`.
  It includes that CPU interval plus backend command recording, waits,
  queue submission and the presentation call. FIFO pacing can dominate
  this interval. GPU duration and time to scanout are unavailable.

Both intervals exclude setup, event polling, temporary storage reset,
statistics collection, captures and output. Convert Windows performance
counter ticks to milliseconds with `1000 × ticks / frequency`.
For each interval in a round, sort the 90 samples. The median averages
ranks 45 and 46. Nearest-rank p95 is rank 86. For each statistic
`spread` is the highest minus the lowest across the three rounds.

Repeat the timing block with a fresh `$run` directory and the same
executable and session. Keep the raw CSVs, summaries, settings,
validation logs, trace and images together. Compare the same views and
counts across processes. Record the range over all rounds, since a
single process can understate the variation. For a later comparison,
alternate the reference and candidate under matched settings. Check
pixels first. Investigate differences larger than the observed spread.
A lower draw count alone cannot establish a frame-time gain.

To check incomplete input, remove the last row from a copy of the CSV.
Run the report on that copy. Expect a nonzero exit with a missing frame
and no summary. Confirm the original still passes. Close the session
to clear the layer overrides. Start a fresh session before repeating
the full guide. Keep local evidence out of Git.
