# Compare game workloads with raylib 6.2

Run this check for the [R8 speed comparison](../../brain/Plans/Release-5-8.md#speed-beside-raylib).
The [results](../../brain/Plans/Speed.md) name the causes of slower scenes.
Use the same Windows desktop, GPU and driver for all three programs.
Leave the window visible. Stop other GPU work before collecting release numbers.

## Build from the project root

Use a Developer PowerShell for x64 with MSVC, Python 3.12 or newer, Jacket with the
raylib 6.2 bindings, and the [graphics tools](../../README.md#set-up-window-and-graphics-tools).
Set `RAYLIB_SRC` to the `src` directory of an unmodified raylib 6.2 source tree.
Set `VULKAN_SDK` to the SDK directory. Use new build and evidence directories for each revision.

```powershell
$fixture = 'verification/fixtures/speed'
$root = Join-Path $env:TEMP ([guid]::NewGuid())
New-Item -ItemType Directory $root | Out-Null
Copy-Item "$env:VULKAN_SDK/Lib/vulkan-1.lib" "$root/vulkan.lib"
$native = Join-Path (Split-Path (Get-Command jaic.exe).Source) 'native-libs/windows-x64'
$env:LIB = "$root;$native;$env:LIB"
python -B "$fixture/build.py" "$root/bin" $env:RAYLIB_SRC
if ($LASTEXITCODE) { throw 'Build failed' }
python -B "$fixture/run.py" "$root/bin" "$root/trial" --debug
if ($LASTEXITCODE) { throw 'Comparison failed' }
```

On a shared desktop, append `--locks $lockDirectory` to each run command.
Use the existing directory shared by the workers. Each program waits for `desktop.lock`.
Measurements also need `timing.lock`. The runner releases the locks after each program.
A hard stop can leave both locks behind. Before resuming, check that your interrupted program
has stopped. Remove only its own stale locks containing `144`. Never remove another run's locks.
After an interruption, repeat the same command with `--resume` and the same build, inputs and environment.
The runner checks `run.sha256` before reusing evidence. The fingerprint covers the programs,
runtime files, assets, paths and options. The runner then compares the pictures again and skips
each completed program with both a log and a start file.
Use fresh directories if the build or test conditions change.

[The build](../fixtures/speed/build.py) compiles the [same scenes](../fixtures/speed/scenes.jai)
with `jaic -o` for Vulkan, Direct3D 12 and raylib. It links the Jai bindings to a fresh
MSVC `/O2 /MD /DNDEBUG` build of raylib for desktop OpenGL 3.3.
The GPU pass also requires a driver that exposes `glMemoryBarrier`.
The reference uses the default configuration. **JPEG and FLAC are disabled by default.**
Only the JPEG load and FLAC music rows use a separate build with those two formats enabled.

## Check the pictures before timing

The [runner](../fixtures/speed/run.py) compares 20 RGBA captures per backend at 1280 by 720.
It checks that vertical sync is off. It resizes raylib's window if the monitor work area
limited its initial size. With `--debug`, the pictures use Vulkan validation and the Direct3D 12 debug layer.
Look for the Khronos validation layer in the Vulkan log. Check for validation errors and
Direct3D diagnostics other than the known clear value warning 820.
The measured runs turn both layers off.

Use `--runs 0` for pictures alone. Open the PNG files under `images`.
Check the blank background, one texture, 16 alternating textures, rectangles, text, individual cubes,
instanced cubes, shaded cubes, animated IQM models, sprites through a render texture and the sprite sheet.
In `atlas-20000`, all three programs cycle through 16 tiles of a 64 by 64 sheet in row order.
The camera has an offset of (4, 6) and zoom 2. Each 16 by 16 tile covers 32 by 32 pixels.
The frame, game and GPU passes draw the same 20,000 sprites in the same order.
The small and large scenes use the same draw order and inputs on all three builds.
For example, the 100 individual cubes and the 100 instances cover the same 400 pixels.
The 64,000 instances cover 256,000 pixels. The render texture and direct sprites should look identical.
Each label is one line. Each cube has 12 triangles. Each actor has its own model and pose update.
Require zero different pixels in `images/pixels.csv`. A blank scene that should contain objects also fails.

For a negative check, copy the evidence directory. Change one byte in a Vulkan RGBA capture in the copy.
Run the following from the project root with `$copy` set to that copy.
The command must fail and identify the capture.

```powershell
python -B -c "import sys,pathlib; sys.path.insert(0,'$fixture'); import pictures; pictures.compare(pathlib.Path(sys.argv[1]))" "$copy/images"
```

## Read the trial

Open `trial.csv` after the runner prints `All pictures match` and finishes one round.
The trial checks the instruments and scene sizes. It cannot establish a winner.
The runner starts a fresh process for each scene in each pass.
Each process presents empty frames for one second before loading the scene assets. This keeps
the previous scene's driver threads out of the measurement. The driver can still choose different
threading modes on separate launches of the same scene. The startup check runs once per
backend per round in its own process. It measures time from launch to the first returned presentation
and samples memory after one second of empty frames. The `startup.txt` row gives the first
presentation counter, counter frequency and working set in bytes.

Each pass warms up for 30 frames per scene and records the next 120.
Compare distributions across passes, since matching indices refer to different frames.

- Use **frame ms** to decide which library runs a scene faster. For a game with 1 ms of
  CPU work per frame, use **game frame ms**. Both come from `plain.exe`, which has no
  renderer probes or process timers. The intervals between frame starts include presentation
  and events. The logs are in `plain/` and `plain-game/`.
- `speed.exe` records CPU measurements in `speed/` and `game/`. Its frame intervals
  help check the cost of the probes. Compare them with the corresponding plain logs.
  All four passes begin with a `clocks` row giving ticks per second, estimated cycles per
  second and total process cycles. The last two fields are zero in plain logs.
  Each `frame` or `game` row gives scene, count, index, main thread ticks (zero in plain
  logs) and frame interval in ticks. Both game passes add 1 ms of busy work before drawing.
- `main thread ms` measures elapsed time on the calling thread through submission.
  It excludes explicit fence waits and swapchain acquisition waits and stops before presentation.
  OpenGL flushes raylib's batch before the swap. Driver stalls inside submission still count.
- `process CPU ms` estimates the mean CPU time per frame across all threads, including
  presentation and event handling. The program reads `QueryProcessCycleTime` just before
  and after the 120 measured frames. Reading it every frame added 0.055 to 0.09 ms in
  large scenes on the test PC. After measurement it estimates the cycle rate from the highest
  `QueryThreadCycleTime` rate across five 2 ms busy intervals. This assumes a stable counter
  rate. Check the raw rates on a new machine.
- Each `gpu` row in `gpu.txt` gives the scene, count, index and nanoseconds from the GPU clock.
  A separate executable queues work ahead of the timed commands so OpenGL can receive a complete
  frame before it starts executing it. This pass never contributes to CPU or frame times.
  Keep and report isolated zero readings on every backend. A zero median fails.

Package size includes the uninstrumented graphics executable, its imported local DLLs,
runtime shader tools, compiled shaders, their `defaults.sha256` manifest and the two IQM files.
It excludes build tools, system libraries and the offline program.

## Read the comparisons

The main thread and process CPU rows explain frame time and never name a winner, with or
without game work. The probes change the compiled renderer. In `shapes-30000` on Direct3D 12
both CPU readings were 30 to 52% above the frame time of the plain program.

NVIDIA's OpenGL driver on the test PC used a second thread even without game work.
Overlapping the game work with that thread made raylib faster than both mrknlib renderers
in the `textures-8000` game trial.

The driver can switch modes between launches of `textures-500`, `instances-100`, `animated-1`,
`shapes-500` and `target-20000`. On each process CPU row, `raylib_single_thread_runs` counts
launches where mean process CPU time did not exceed mean frame time in the same CPU log.
This suggests one active thread. The plain launch may use a different mode.

**No frame-time winner for `shapes-30000`.** The compiler's placement of mrknlib code changes frame
time on both renderers. Twenty builds with 0 to 33 unused print calls gave medians of
1.23 to 1.89 ms on Direct3D 12 and 1.19 to 1.48 ms on Vulkan. Raylib took 1.92 to 2.00 ms.
On Direct3D 12 the plain and instrumented programs took 1.34 and 2.00 ms. This is why both
passes use the plain program for frame time. Repeating one build misses this variation.
The GPU rows still use the usual comparison rule.

## Check the GPU measurement

OpenGL drains the previous frame with `glFinish`, draws 2,500 translucent full-screen rectangles,
then ends the rectangle query and calls `glMemoryBarrier` with all barrier bits before flushing.
The barrier keeps the first scene draws from overlapping those rectangles. A new
`GL_TIME_ELAPSED` query measures just the scene.
After flushing the scene the program checks the rectangle query. If its result is already available,
the queue may have emptied too soon and the run fails. Results for the scene are read after all its frames.

The build adds timestamps to disposable copies of both mrknlib renderers. Vulkan records 2,500
clears in a preceding render pass and inserts a pipeline barrier before the first timestamp.
Direct3D 12 records 500 partial clears and transitions the back buffer to the presentation state
before its first timestamp. Both read the previous result after the existing fence.

To check these boundaries on a different GPU, rebuild in separate directories for each change.
Compare the GPU medians with the original run.

1. Add 1 ms of busy work halfway through the texture loop using the clock in the game pass.
   It should leave `textures-8000` GPU time nearly unchanged.
2. Double the preceding rectangle or clear count. The elapsed time of the GPU program should
   rise while the measured scenes stay about the same.
3. Change the large instance count from 64,000 to 32,000 in the scene list. The same mesh now
   draws half the triangles and should take about half the GPU time.
4. Run the individual draw scene at 50, 100, 200 and 400 cubes. Its medians should increase
   with the draw count. Compare the small scenes with the empty frame to catch a missing barrier.
5. Compare the ordinary and game results in another trial with the scene loop in the runner
   reversed. Look for a change in main thread time without a matching change in process CPU time,
   especially for `textures-8000`.

## Check audio and loading

[The offline program](../fixtures/speed/offline.jai) opens no window or audio output.
The `frequency` row gives ticks per second. Other rows give kind, input, quantity, index and ticks.

- Mixing measures 512 stereo frames at 44100 Hz after four warm-up blocks.
  It plays 1, 8, 64 or 400 voices at the output rate, at 22050 Hz, or at pitch 1.5.
  It checks channel levels and the frequency of a 441 Hz tone. Loading and alias creation occur before timing.
  A mixer taking longer than 11.61 ms per block cannot sustain that rate on this thread.
- Loads include file reads from a warm cache. Compare 512 by 512 images, two seconds of stereo audio,
  the same 2048 triangles as OBJ and glTF, and 95 ASCII glyphs at 32 pixels.
  Model parsing stops before upload. Font loading stops before atlas construction. Cleanup follows timing.
- Music measures 100 stream updates of 100 ms each. Both programs consume the samples between updates
  and check for sound outside the timer. The two-second recordings repeat. The XM and MOD songs use
  the project's [song generator](../fixtures/module_songs.jai). Each row covers ten seconds.

## Collect release numbers

When the PC is quiet and the release comparison is authorized, run at least five alternating rounds.
Keep the raw files and the exact source revision with the results.

```powershell
python -B "$fixture/run.py" "$root/bin" "$root/release" --runs 5
python -B "$fixture/report.py" "$root/release" --runs 5
```

[The report](../fixtures/speed/report.py) takes the median and nearest-rank 95th percentile
of each set of 120 frame readings. Process CPU time has only a mean per round. The table
shows the median and range across rounds for each statistic.

An eligible row says `repeat` if any program's highest round value exceeds its lowest by more than 25%.
Otherwise `lower` or `higher` means mrknlib's range lies entirely below or above raylib's
without touching it, and the larger median exceeds the smaller by more than 10%
(5% for `game frame ms`, no margin for memory or package size).
Other eligible comparisons say `about equal`.

For a flagged frame time, save a copy of that scene's logs for every round and all three
programs. Delete only its `.start` files under `plain/` for `frame ms` or `plain-game/` for
`game frame ms`. For other measurements, save the full log and remove its matching start file
(`gpu.start`, `startup.start`, `offline.start` or raylib's `extra.start` for JPEG and FLAC).
Run the same command once with `--resume`. Record `no winner` if the row still says `repeat`.
Keep the first values of all rows that did not say `repeat` before.

Investigate a slower result with a separate profile or controlled experiment before attributing
a cause. Preserve the evidence and remove the disposable build directory.
