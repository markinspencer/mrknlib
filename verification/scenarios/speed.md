# Compare game workloads with raylib 6.2

Run this check for the [R8 speed comparison](../../brain/Plans/Release-5-8.md#speed-beside-raylib).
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
python -B "$fixture/run.py" "$root/bin" "$root/trial" --debug --plain
if ($LASTEXITCODE) { throw 'Comparison failed' }
```

On a shared desktop, append `--locks $lockDirectory` to each run command.
Use the existing directory shared by the workers. Each program waits for `desktop.lock`.
Measurements also need `timing.lock`. The runner releases the locks after each program.
After an interruption, repeat the same command with `--resume` and the same build, inputs and environment.
The runner rechecks the pictures and skips programs with both a log and a completed start file.
Use fresh directories if the build or test conditions change.

[The build](../fixtures/speed/build.py) compiles the [same scenes](../fixtures/speed/scenes.jai)
with `jaic -o` for Vulkan, Direct3D 12 and raylib. It links the Jai bindings to a fresh
MSVC `/O2 /MD /DNDEBUG` build of raylib for desktop OpenGL 3.3.
The reference uses the default configuration. **JPEG and FLAC are disabled by default.**
Only the JPEG load and FLAC music rows use a separate build with those two formats enabled.

## Check the pictures before timing

The [runner](../fixtures/speed/run.py) compares 19 RGBA captures per backend at 1280 by 720.
It checks that vertical sync is off. It resizes raylib's window if the monitor work area
limited its initial size. With `--debug`, the pictures use Vulkan validation and the Direct3D 12 debug layer.
Look for the Khronos validation layer in the Vulkan log. Check for validation errors and
Direct3D diagnostics other than the known clear value warning 820.
The measured runs turn both layers off.

Use `--runs 0` for pictures alone. Open the PNG files under `images`.
Check the blank background, one texture, 16 alternating textures, rectangles, text, individual cubes,
instanced cubes, shaded cubes, animated IQM models, and sprites through a render texture.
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
The optional `plain.txt` records frame intervals without the renderer probes.
Compare those intervals with `speed.txt` to check the cost of measurement.

Each pass warms up for 30 frames per scene and records the next 120.
The three timed passes use the same scenes. Compare distributions across passes, since matching indices
refer to different frames.

- The ordinary pass runs the drawing code without game logic or GPU probes.
  Each `frame` row in `speed.txt` gives the scene, count, index, CPU ticks and frame interval in ticks.
  CPU time measures elapsed time on the calling thread through submission. It excludes work on
  other threads, explicit fence waits and swapchain acquisition waits. It stops before presentation.
  OpenGL flushes raylib's batch before the swap. Driver stalls
  inside submission still count. Frame time measures consecutive starts, including presentation and
  events. The last sample ends after the last presentation.
- The `game cpu ms` and `game frame ms` rows include 1 ms of busy work before drawing each frame.
  The `game` rows in `game.txt` have the same fields as `frame`. This extra work can move OpenGL driver
  work to another thread on NVIDIA and reverse the frame-time comparison for `textures-8000`.
- Each `gpu` row in `gpu.txt` gives the scene, count, index and nanoseconds from the GPU clock.
  A separate executable queues work ahead of the timed commands so OpenGL can receive a complete
  frame before it starts executing it. This pass never contributes to CPU or frame times.
  Keep and report isolated zero readings on every backend. A zero median fails.

The `startup` row gives the first presentation counter, counter frequency and working set in bytes.
Startup measures process launch through the first returned presentation of the background.
The runner reports the working set one second later while presenting empty frames.
Package size includes the uninstrumented graphics executable, its imported local DLLs,
runtime shader tools, compiled shaders, their `defaults.sha256` manifest and the two IQM files.
It excludes build tools, system libraries and the offline program.

## Check the GPU measurement

OpenGL drains the previous frame with `glFinish`, draws 2,500 translucent full-screen rectangles,
then ends and flushes that batch before starting a separate `GL_TIME_ELAPSED` query for the scene.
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
of the 120 frames per scene. It reports the median and range across rounds for each statistic.
Overlapping ranges count as equal. Investigate a slower result with a separate profile or controlled
experiment before attributing a cause. Preserve the evidence and remove the disposable build directory.
