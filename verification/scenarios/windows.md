# Verify a Windows release candidate

For R2, use the [Windows Vulkan checklist](release-2.md). The
full two-backend checks and performance comparison below apply
to [R2b](../../brain/Plans/Release-2b.md).

Run the [full checklist](../../brain/Plans/Specification.md#windows-verification-checklist)
on Vulkan and Direct3D 12 at the same commit. Use one Windows x64 desktop
at 100% scale. Start with clean disposable copies, including one in a path
with spaces. Keep the original source and assets unchanged for comparison.

Follow the [Windows setup](../../README.md#dependencies-and-downloads)
for Jacket, MSVC, SDL3, both renderers and Python. Run the
[workspace checks](../../README.md#run-the-workspace-checks). Start each
scenario in a fresh PowerShell session with the same tool setup. Run commands
from the checkout root unless the scenario changes folders.

## Compare renderer performance

R2b release verification requires a [full comparison](benchmark.md#compare-revisions)
on both APIs. Set `$baseline` to the reviewed reference. Record the reason in
the release issue before running the command.

```powershell
$candidate = (git rev-parse HEAD)
$run = "verification/runs/release-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $candidate $run --full-reason "Windows release candidate against the reviewed baseline"
if ($LASTEXITCODE) { throw "Release comparison failed. See $run/report.md" }
```

Stop if the comparison fails, is inconclusive or lacks valid evidence.
A skip, preview or smoke result cannot satisfy this check. Keep the rendered
images, native work records, calibration and comparison reports. Include the
quad, grid, upload and [distinct-handle](benchmark.md#compare-scenes-with-distinct-meshes)
cases. For ordinary development use [automatic selection](benchmark.md#compare-revisions).

## Run the examples

Check the [standalone consumer](consumer.md) first. Then build the
[pointer example](../../README.md#run-the-pointer-example) with the defaults.
Expect Vulkan. Confirm the default with the [clear fixture](clear.md).

Run this block for Vulkan. For R2b, repeat it with `'d3d12'`
in the first line. Close each example to start the next one.
Compare the controls, images and terminal output with the
[example descriptions](../../README.md#run-the-pointer-example).
Check [resized frames](#check-resized-frames) before closing each relevant window.

```powershell
$backend = 'vulkan'
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
$examples = 'pointer', 'camera', 'shapes', 'texture', 'sprites', 'effects', 'targets'
$examples += 'measure', 'text', 'camera3', 'scope', 'mesh', 'model'
foreach ($name in $examples) {
    $exe = ".\build\$name-$backend.exe"
    jaic "examples/$name.jai" -import_dir modules -exe $exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Build failed for $exe" }
    & $exe
    if ($LASTEXITCODE) { throw "Check $exe" }
}
```

Run [sound](../../README.md#play-a-sound-while-drawing) separately for each
renderer. To keep the output off the speakers, use a fresh session and
set `$env:SDL_AUDIO_DRIVER = 'disk'` before launch. Use `left.wav` from
the [playback check](playback.md) and set `$env:SDL_AUDIO_DISK_OUTPUT_FILE`
to a new absolute file path for each run. Close the session afterward.

Use the [renderer information scenario](renderer-info.md) to inspect the
overlay and compare typed swapchain data with native diagnostics on both APIs.
Run the [external image](image-formats.md) and [default font](default-font.md)
scenarios to verify image decoding, packaging and the built-in label.
Use the [scope example check](scope.md#run-the-overlay-example) for the
white rectangle after the 3D view.

## Check resized frames

Save the original client image. Resize the client to 800 by 480 pixels.
Windows can stretch the old frame to the new size. Count from (0, 0)
at the top left and wait for the expected pixels before saving the frame.

- For [mesh](mesh.md#check-the-example), check all six arrow points in
  the 800 by 480 row. In particular, require RGB (74, 237, 220) at
  (196, 264) and (255, 151, 101) at (603, 264).
- For [text](text.md#inspect-the-example), expect the entire 640 by 400
  image at (80, 40). The divider starts at (256, 264).
- For [targets](targets.md#inspect-the-example), keep the 640 by 320 image
  at (0, 0). Both sunsets still start at (48, 128) and (208, 32).

For text and targets, expect the original background everywhere else.
Compare every RGB pixel. For all three examples, minimize and restore.
Require an exact RGB match with the resized frame. A timeout fails the check.

## Collect evidence for each renderer

Record the commit, [host and tool versions](benchmark.md#build-the-benchmark-and-record-the-host),
commands, exit codes, adapter, driver, actual renderer, format and dimensions.
Run paired procedures as written for both builds. When repeating a portable
example or fixture, use the matching [build options](../../README.md#select-a-windows-renderer)
and shader files.

1. Run the [package scenario](package.md) and inspect relocated frames on both
   backends. Check [external imports](consumer.md), missing modules, [shader tools](shaders.md)
   and [renderer selection](renderers.md). Try building the Vulkan pointer
   example without `vulkan.lib` on `LIB`. Expect a link error naming the file.
   Restore the path and rebuild. Reject invalid and repeated renderer choices.
   Omit the unused backend's sources and shader outputs in a separate copy.
   Check imports, run again and compare frames. Force each selected renderer
   to fail at startup. Require a diagnostic, no fallback and successful retry.
2. Check the [window](window.md), [input](input.md), [pointer](pointer.md)
   and [frame recovery](frame-recovery.md) on both renderers.
   Capture clicks, drag, resize, minimize and restore. Check Escape and Close.
   For the Direct3D 12 pointer check, set `$shaderFolder = 'dxil'` and
   `$missingShader = 'rectangle.vert.dxil'` in the disposable-package step.
   Use the Direct3D 12 pointer executable and retain both DXIL manifests.
3. Run the [2D](drawing.md) and [3D](geometry.md) comparisons and the
   [scope scenario](scope.md), including their failure cases. Inspect the
   saved frames against each scene's expected pixels and the other renderer.
   Require exact RGB for these fixed scenes and exact RGBA for target
   readbacks. Check native draws and resource lifetimes.
4. Verify the [1,000 rectangles and forced split](drawing.md#count-draws-at-the-native-commands).
   Check [benchmark](benchmark.md) images and native counts on both before
   timing either one. Disable diagnostics for timings. Compare median and
   p95 CPU submission and frame times under matched settings.
5. Run the [audio checks](audio.md) and [playback checks](playback.md). Check WAV
   samples, device failure and recovery, overlapping voices and gain changes.
   Inspect input and drawing during playback on both renderers. Disk output
   measures the mix without testing speakers or physical device latency.

Check [diagnostics through shutdown](renderers.md#inspect-diagnostics).
Record unavailable layers and investigate warnings or errors. Keep the
logs, lossless captures, audio samples and timing reports in the
[local run folders](../README.md#add-a-product-scenario). Keep the release
open if either run fails or lacks required evidence.
