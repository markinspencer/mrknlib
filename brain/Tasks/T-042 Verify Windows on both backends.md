---
status: Complete
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-041]
owner:
question:
reviewer:
---

## Outcome

A clean Windows machine can run the complete public surface on Vulkan and Direct3D 12.

## Scope

Exercise both backend selections on the same candidate. Capture actual output and diagnostics. Check examples without private tool paths.

## Acceptance checks

- [x] Run the full Windows verification checklist separately on Vulkan and Direct3D 12. Record actual renderer identity and compare both outputs to references.
- [x] Exercise explicit backend failure and validate that selecting one backend does not require the other at runtime. Record audio and performance checks.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

Follow the [Windows verification checklist](../Plans/Specification.md#windows-verification-checklist).

## Human input

## Checkpoint

All Windows checklist rows passed on 761be08 for both renderers. Use this candidate for the final audit.

## Progress and verification

### Release candidate

Verified `761be0835c0f784cf1ea2663028c60ae75ad6a67` against
`b7311ad3ea7c026081aafa7684daaac4aef6f11e`. This is the common
Windows candidate for Vulkan and Direct3D 12. It keeps the
library, shaders, examples and build tools from T-041. Run the
[Windows checklist](../../verification/scenarios/windows.md)
from a clean checkout. The local records below are under
`verification/runs/T-042/`. Each verdict lists the commands,
inputs and evidence. The review covers this host and revision.

### Corrections before the final run

- release_audio (`0212d0a`) replaced the hardcoded Vulkan
  expectation in both sound fixtures. The Direct3D programs had
  drawn the expected pixels but failed the old identity check.
- release_guide (`cc30907`) documented the paired checks.
  The T-040 text probe and the first mesh capture here accepted a
  stretched old frame after resize. The
  [resize check](../../verification/scenarios/windows.md#check-resized-frames)
  now requires content at the new size and an exact restored
  image. Replay `guide/resize.py` in the worker proof folder.
  The rejected mesh frame missed the two side arrows and differed
  at 21,296 pixels. The original text capture differed at 27,134.
  A timeout fails the check.
- release_clients built all 14 examples and 24 shared fixtures
  for each renderer without the other backend's sources and
  checked selected import libraries, startup failure and recovery.
  See `clients/verdict.txt`.
- windows_audio placed `b9ab4da7178e77db835762ab44ab88b2f9a41cdd`
  on hold. Windows PowerShell 5.1 treated SDL's disk driver
  announcement on standard error as a terminating error before
  sample verification. windows_2d passed its portion. windows_3d
  stopped before the timing run. See `audio_check/winps.log`
  and the original reviews in audio_check, native and geometry.
- release_audio (`bdab7bc`) updated only the
  [playback guide](../../verification/scenarios/playback.md).
  It keeps diagnostics in `playback.err`, displays them, checks
  the program exit code and validates the samples using
  `playback.log`. Both renderers passed from a path with spaces
  in Windows PowerShell 5.1 and PowerShell 7.7. A missing WAV
  still stopped the check. See `audio_fix/verdict.txt`.

### Fresh review of the same corrected revision

- check_release_2d, `native2/verdict.txt`, PASS. A fresh detached
  clone and ordinary and spaced exports matched all 191 files.
  External consumers, defaults and explicit choices, failure and
  recovery, clicks, clipping, drag, resize, minimize, restore,
  grouped input and both exits passed. The 48 reference images
  matched all 3,900,800 RGB pixels per API. Four readbacks
  matched all 192 RGBA texels. Both renderers matched the
  expected transforms, effects, text metrics and clipping,
  55 example images, 38 control captures and ten replays.
  The native counts agreed on 1,446 draws in 108 presentations.
  The 1,000-rectangle grid drew once and the forced split
  submitted 12, 12 and 6 vertices. All 95 Direct3D shutdown
  records showed completed fences and zero device references.
  The review supplied the deliberately invalid shader binding
  before its negative check. The local rerun script now puts
  fixture generation first. The individual checks ran, and
  the reordered script passed a syntax check.
- check_release_sound, `audio2/verdict.txt`, PASS. Isolated
  builds and import checks excluded the unused backend.
  Invalid and repeated selectors, missing modules, missing shader
  tools, missing Vulkan loader and unsupported Direct3D feature
  level produced diagnostics. Recovery did not switch backends.
  The driver loaded d3d12.dll during Vulkan swapchain creation
  even in a Vulkan-only historical build. This was distinct
  from a direct import or a call by the library.
  The original 5.1 failure reproduced on both APIs. Eight
  corrected playback runs and eight missing-WAV controls passed
  with both shells and both launch forms. The two 441 and 882 Hz
  signals overlapped during input. Gain, stop, active close,
  silence, restart with 17,640 frames at 630 Hz and recovery
  without a device passed. All 41 paired sound captures and
  seven directed key states matched. The reviewer also checked
  the raw benchmark files independently.
- check_release_3d, `geometry2/verdict.txt`, PASS. All 51
  comparisons and 16,850,944 RGB pixels per renderer matched
  T-041 and each other. Checked near clipping, depth, winding,
  textures, the cabin and overlay, resize and restore, 126 mesh
  retirements and 14 failure and retry cases. Actual draw
  parameters matched. The full 10,000-object scene drew in
  10,000 scalar calls or ten instanced calls. Culling the sparse
  view kept the same pixels with one draw of 1,000 instances.
  The 1,023, 1,024 and 1,025 instance boundaries passed.

### Host and limits

Windows 11 Pro x64 build 26200, Intel i7-9700K, NVIDIA GeForce
RTX 2060 driver 32.0.16.1088, 1920 by 1080 at 100% scale.
Jacket 0.47.0, MSVC 14.44.35207, Windows SDK 10.0.26100,
SDL 3.4.22, Vulkan runtime 1.4.341 and SDK 1.4.370.0,
DXC 1.10.0.5607 and 1.8.2502.11, Python 3.14.11.
Vulkan B8G8R8A8_UNORM and Direct3D 12 R8G8B8A8_UNORM.
The task checker, 15 workspace tests and link checks passed.
Vulkan synchronization and object lifetime validation were
active. The fresh cache message cleared after first use.
The registry lookup warning did not prevent SDK layer loading.
No validation errors or hazards were observed.

Windows reported `0x887A002D` for the optional Direct3D debug
layer. Used HRESULTs, native commands, fences, references and
actual frames. No live Direct3D debug validation or real device
loss was tested. The tests used window messages and addressed
SDL events in disposable copies. A background key message
without a window ID was ignored. The default WASAPI output
opened silently. Synthetic SDL disk output verified the mix.
No physical keyboard, speaker, latency or other display scale
was tested.

### Rendering costs on the candidate

The same executable per renderer passed correctness and timing.
See `geometry2/timed/`, `geometry2/summary.log` and the independent
sample audit in `audio2/`. Both renderers used 800 by 600 at
60 Hz, optimized Jacket builds, seed 173, full and sparse views
at 100, 1,000 and 10,000 objects. Vulkan used FIFO and Direct3D
12 used Present(1,0). Diagnostics were disabled for timing.
Ten processes ran separately. Each renderer produced 14,580
measured frames with 15 warm-ups and 90 samples per path, case
and round. Three rounds plus reversed starting orders gave six
pairs per comparison. All 1,824 report values matched the
independent calculations. Retained all samples.

Medians of paired changes in milliseconds at 10,000 objects
follow. Positive values cost more time. Queue time covers
begin_3d through end_3d. Frame time includes waits and
presentation from begin_frame through end_frame.

| Comparison | CPU queue median | Frame median | Frame p95 |
| --- | ---: | ---: | ---: |
| Vulkan, instanced minus scalar, full | +0.263275 | +0.132050 | +0.014400 |
| Direct3D 12, instanced minus scalar, full | +0.551600 | +0.114150 | +1.947300 |
| Vulkan, culled minus instanced, sparse | +0.381700 | -0.013600 | +0.106100 |
| Direct3D 12, culled minus instanced, sparse | +0.670775 | +0.027500 | -0.651700 |

The full-view Direct3D frame p95 rose in all six pairs by
0.9399 to 2.4976 ms. The median increase exceeded both paths'
round spreads of 0.2795 and 1.3305 ms. The fifth percentile
fell by 1.73565 ms. Longer and shorter intervals tended to
alternate. Both paths averaged about 16.64 ms. The queue cost
varied between runs, including a reversal in T-041. The reduced
draw count is repeatable. No general frame rate improvement
or GPU time is established. Keep instancing and culling optional.
