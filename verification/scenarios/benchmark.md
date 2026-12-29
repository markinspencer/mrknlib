# Measure mesh submission and frame time on Windows

Use a connected Windows x64 desktop at 100% display scale. Follow the
[compiler setup](../../README.md#build-the-standalone-consumer) and
[graphics setup](../../README.md#set-up-window-and-graphics-tools).
Use Python 3.12 or newer for the [report](../benchmark.py).
Run the [3D comparison](geometry.md) first. Use one fresh PowerShell
session per renderer from the same clean checkout. Start with `vulkan`.
Change `$backend` to `'d3d12'` in the second session. Complete the
correctness checks on both before timing either one.

Run the [reusable grid benchmark](large-mesh.md) alongside these
quad cases. It holds the image and draw count fixed while increasing
the indexed geometry from 48,388 to 3,096,580 triangles.

The [focused comparisons](focused.md) draw lit and unlit copies of the same mesh.

## Compare revisions

For M12, follow the [R2b comparison policy](../../brain/Plans/Release-2b.md#m12-comparison-policy)
and [run the M12 profile](#run-the-m12-profile). Schema 4 implements section A of that policy.
A qualification run on the comparison host must pass on both APIs before a comparison can certify R2b.
The existing defaults and archived verdicts below remain valid for their original profiles.

Follow sections C and D for the direct comparisons and host. The [startup profile](startup.md) belongs to
[static mesh storage](../../brain/Plans/Mesh-storage.md#startup-costs).
Draw the sustained lit grid in the [focused comparisons](focused.md).
Run the 33 original workloads and the compatible queue workloads on both APIs.

Use a clean Windows x64 desktop at 100% scale. Keep the display, refresh
rate, power plan and graphics driver fixed. Reserve the desktop and GPUs
until the command finishes. Use the active desktop session with the tools
from the [Windows setup](../../README.md#dependencies-and-downloads) on
`PATH`. Make sure `SDL3.dll` is on `PATH` with the matching import library
available to Jacket.

Start with the [focused scenarios](../README.md) and inspect the rendered
output on each affected backend. For potential renderer impact, choose the
[reviewed baseline](../../brain/Plans/Release-2.md#performance-comparisons)
and preview the decision without launching a GPU workload or writing files.

```powershell
$baseline = '<reviewed baseline commit>'
$candidate = (git rev-parse HEAD)
$run = "verification/runs/comparison-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $candidate $run --renderer-change --dry-run
```

The preview shows the decision, reason, revisions, backends and sample
settings. Remove `--dry-run` to apply the decision. Changes under
`modules/mrknlib` select smoke, including shared window and platform code
and new backend inputs in any format. The selector excludes Markdown
documentation and the dedicated input, SDL event, audio and wave sources.
Changes to shaders, build scripts or benchmark inputs also select smoke. Check the
actual diff for risks that paths alone cannot identify. Use `--smoke`
on its own to force a short check. Investigate suspicious results with a
focused reproduction. A skip or a smoke pass cannot certify performance.

For full measurements, **replace** `--renderer-change` with `--full-reason`
and give the specific reason from the issue on one line. A command without
a mode now fails before launching. Reserve full runs for a required gate,
a reproduced regression or its fix, a performance-critical change or a
performance claim.
Identical revisions are valid for a required control. The
[Windows release check](windows.md#compare-renderer-performance) always uses
this mode.

```powershell
$run = "verification/runs/mesh-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $candidate $run --full-reason "Verify the fix for the reproduced Vulkan mesh queueing regression"
if ($LASTEXITCODE) { throw "Benchmark comparison failed. See $run/report.md" }
```

The runner saves the reason in `plan.json` before launching a workload.
Keep a separate output directory for each run. Reuse matching evidence
through replay when fresh measurements are unnecessary.

The command checks both archived workload drivers against the
[reviewed adapters](../compare/driver.py) before it compiles either
revision. It builds each revision with its own shaders and validates
exact RGB captures and native indexed work before timing.
Replay requires the recorded shader and fixture build commands, their
logs, and the full artifact inventory for each backend. It verifies the
staged shader script and inputs against the revision archive. The host
and phase snapshots record the Windows version, each CPU's load, GPU
driver versions, active display settings and active power scheme.
The initial baseline at `97b622f2bf0337407fbbfe40e251b94f0cf0ba7c` uses
the reviewed legacy adapter. It pairs matching original fixture files
with the runner's [archived comparison drivers](../compare/legacy).

New comparisons include the distinct-handle driver. A full run with ten pairs
uses schema 6. Smoke runs and full runs with other pair counts use schema 5. The
source receipts identify whether that driver came from the revision or from
the hash-pinned schema 2 adapter for an older revision. Replay uses the plan
schema to reconstruct the fixture inventory and exact instrumentation, and to
choose the rules for untimed checks. The typed renderer adapter keeps its
own revision-local drivers and emits the same canonical renderer record from
fields. Human-readable labels can change without changing that record.

| Plan schema | Workloads per backend | Equal validation ticks in an untimed distinct check with draws | Debug layer records in an untimed Direct3D 12 check | Verdict rules |
| --- | --- | --- | --- | --- |
| 1 | 27 | No distinct checks | Invalid | Original |
| 2 | 33 | Invalid | Invalid | Original |
| 3 | 33 | Accepted | Accepted if complete | Original |
| 4 | 33 | Accepted | Accepted if complete | [M12 policy](#run-the-m12-profile) |
| 5 | Up to 39 | Accepted | Accepted if complete | Original |
| 6 | Up to 39 | Accepted | Accepted if complete | [M12 policy](#run-the-m12-profile) |

Schemas 1 through 4 replay with the original workload lists and verdicts. Never change the
schema of archived evidence to clear an invalid verdict. Collect a new run.

The comparison command turns the Direct3D 12 debug layer off. For a separate
functional check, build a fixture from a revision that includes
`af6d35d2eeedaff4e8daa39904cd410cf9445bfa` (#62). Run its recorded `check`
command with `MRKN_D3D12_DEBUG=1`. The renderer adds three records to that log.

| Position | Record | Required values |
| --- | --- | --- |
| Directly after `RUN` | `Direct3D 12 debug layer enabled.` | Exact text |
| Next, before `DEVICE` | `Direct3D 12 <adapter> RGBA8_UNORM <extent> buffers <count>, RTV stride <bytes>, completed fence 0` | The adapter, extent and buffer count in `DEVICE`, and a positive stride |
| Between `MEMORY` and `PASS` | `Direct3D 12 shutdown fence <n>/<n>, device references 0` | One signal per frame, one for the texture upload, one for the font atlas if drawing text and one for the solid texture if drawing with the sun shader |

Revisions without #62, such as `c93256cb22287727dfbc16cb87446d30de7ccbb4`,
print `DXGI_FORMAT_R8G8B8A8_UNORM` instead of `RGBA8_UNORM` in the second
record. The reader rejects their debug logs. Comparisons run without the debug
layer, so this limit does not affect them or their archived verdicts.

Read the original log with its receipt through `checked_launch` in the
[runner](../compare/runner.py). Never remove lines first. The reader rejects
a missing, repeated, moved or changed record and every other Direct3D 12
message. It also rejects these records in timed launches and Vulkan logs.
A log with none of them follows the ordinary protocol and can still pass.
When a check requires the debug layer, confirm that the original log has
the records.

To check these rules, copy a passing log, its receipt and its images. Change
the copied shutdown fence to `<n - 1>/<n>` and save the new SHA-256 as
`log_sha256` in the copied receipt. Expect an error that shows the required
shutdown record.

The adapter covers the complete workload fixture set, including draw
dispatch, scene generation, the clock and wait logic, and the capture
and renderer checks. Replay reconstructs the expected staged sources
and probe from the archive and the runner's instrumentation. Altering
a source and recalculating its saved hash fails this check.

The runner uses each archive's source layout to place the API clock probes.
Earlier archives put them in `window.jai`. Current archives put the frame
clocks in `frame.jai` and the view clocks and camera snapshot in `draw_3d.jai`.
The frame owner adapter places the same probes at the updated
`begin_frame` and `end_frame(owner)` signatures.
The `raylib calls` adapter covers the renamed calls. Its probes are in `begin_frame`,
`end_frame`, `begin_mode_3d` and `end_mode_3d`. They stop a camera without
perspective, because the renderer record has no field for it.
The `light by shader` adapter covers revisions without the calls for lit meshes. Its probes and
its 33 common workloads are those of `raylib calls`. Four fixtures have another hash, because the types
`Pose` and `Mesh_Copy` of `mesh_shared.jai` replace `Transform3` and `Mesh_Instance` of the library.
For the split layout, replay also compares module sources that the probes leave
unmodified against the source archive.

Windows open with the optional frame cap off. Keep it off in benchmark
fixtures so the existing API timestamps measure the uncapped loop. Check
the public frame limit independently of the renderer probes.
[Frame timing scenario](timing.md) · [R2 Vulkan checklist](release-2.md)

### Approve a new driver adapter

Review the full fixture diff against a reviewed adapter. Verify that
each path submits the same inputs and uses the same draw and culling
operations, even when the image and native draw counts are identical.
Check clock boundaries, explicit waits and the capture oracle. Use the
same backend settings and review the outputs on both APIs. Record the
reviewed commit and evidence, then add the complete bundle identity to
[the reviewed adapters](../compare/driver.py) from the committed source.
The runner rejects unknown bundles until this review is complete. Keep
the comparison on separate, clean builds for both revisions.

### Compare with revisions that have calls for lit meshes

The calls for lit meshes are gone since #123. All 33 original workloads stay comparable
with every older revision. The focused and startup profiles have rows with light. If one side
has no such calls, the run leaves these rows out on both sides. `report.md` and the console name them
with the reason. Replay accepts the shorter list only if one of the two archived revisions has no such calls.
Compare two older revisions to see the cost of the old calls.

### Compare queued draws

The common comparison adds one `queue` launch per side, mode and pair. It measures the
public calls between opening and presenting the frame. The launch reverses case order
on even pairs. It checks one complete 800 × 600 RGB capture per case in check mode.
Each 2D case issues one non-indexed draw with one instance and zero indices.

| Case | Public calls per frame |
| --- | --- |
| `shapes` | 1,680 rectangles, 1,680 lines and 1,680 circles, each band drawn three times (15,120 calls) |
| `text` | 44 lines of 80 characters at size 10 |
| `sprites` | 10,000 draws of a 5 × 4 texture |
| `sun-1000` | 1,000 single mesh draws, 6,000 indices |
| `sun-10000` | 10,000 single mesh draws, 60,000 indices |
| `sun-copies-10000` | One instanced draw with 10,000 copies and 60,000 indices |

For a regression, the CPU median must rise by more than 0.05 ms or 5% of the baseline,
whichever is larger. Calibration noise can raise the limit further. At serialized
baselines of 0.56 ms for shapes, 0.25 ms for text and 0.55 ms for sprites, the
0.05 ms floor corresponds to about 9%, 20% and 9% respectively.
For `sun-1000` at 0.33 ms, 0.05 ms is about 15%. For `sun-10000` at 3.4 ms, the
5% limit is 0.17 ms. For `sun-copies-10000` at 0.08 ms, 0.05 ms is about 63%.

These rows also react to where the compiler places code that did not change. On the test
host, a library function that is compiled but never runs moved `shapes` by up to 0.09 ms,
`text` by 0.07 ms, `sprites` by 0.20 ms and `sun-10000` by 0.40 ms (12%). A harmless edit
can therefore count as a regression. Before blaming a change, repeat the comparison with
such functions of a few sizes on both sides, for example behind a condition in
`begin_frame` that is never true. Blame the change only if the slowdown stays. After
editing the queue driver or updating the compiler, check that the step from `7e9c52b` to
`b3c01d5` still counts as a regression of `shapes` in serialized mode on both renderers.

The sun cases use a textured quad with normals and a different tint per column.
One setup frame draws a single quad and waits for completion before the first case.
This prepares the shader's solid texture outside the measured frames. The 10,000
singles and copies use the same transforms and colors. Each case changes the
background marker so a previous capture cannot pass.

The runner supplies the package's pinned [vertex](../../assets/shaders/sun.vs) and
[fragment](../../assets/shaders/sun.fs) programs to both archives.
The archived copies may differ. The report gives the SHA-256 of both shader sources
under `sun_shaders`. Each build records the same hashes under `drivers` in `build.json`. Put
`shaderc_shared.dll` and, for Direct3D 12, `spirv-cross-c-shared.dll` on `PATH`.
The builds must use identical copies. The reviewed v0.6.0 driver (`4cf4e7f`) supports
these draws on Vulkan. Direct3D 12 gained the public path in `33ba242`, so comparing
against v0.6.0 omits only the three Direct3D 12 sun rows.

v0.6.0 supports all three 2D cases on both renderers. The text row
exercises the built-in font. Its 10-pixel glyphs with one pixel of spacing arrived in
`e954616`. The comparison requires the same font data and raylib calls on both sides.
v0.2.1 uses different calls and a 6 × 13 font. Check `workloads` and `left_out` in
the preview. The report names each omitted row and the reason. Replay checks the list
against both archives. A wrong fingerprint, missing picture or different count fails
the run. A smoke run adds 184 launches across both APIs when the queue rows apply.
Allow about 2.5 extra minutes for the four queue builds and 184 launches on the
Windows test host. This excludes waits between launches.

### Compare v0.2.1 with the raylib calls

The defaults of the library changed after `v0.2.1`. The current drivers ask for
the old behavior themselves, so both revisions get the same work.

| Difference in the library | What the drivers do |
| --- | --- |
| A new texture repeats at its edges | Set `CLAMP` in `clamped_texture` |
| The vertical field of view is in degrees | Pass 90 and hash the radians |
| The clip planes belong to the library | Set 0.1 and 1000 for quads, 1 and 1000 for grids |
| Escape closes the window | Turn the exit key off |
| A window has a fixed size | Ask for a resizable window |
| A draw takes a material and matrices | Convert colors, positions and scales before the clock starts |

The camera hash covers twelve numbers in one order. They are the position, the target,
the up vector, the field of view in radians and both clip planes. It therefore
matches the hash of `v0.2.1` for the same view.

`mesh_shared.jai` belongs to this bundle, because it sets the clamp and the camera
numbers. Any change to it needs a new review and triggers the automatic selection.
The older bundles keep the drivers of their own revisions. The startup and focused
drivers of the frame owner adapter now come from the [archived drivers](../compare/legacy).

The evidence compares `v0.2.1` with the drivers at
`6af1a3eae752ab222c32d0f48a90e0c8a585de0a`. Both backends ran every quad, grid,
upload and distinct workload in the untimed check with validation active.
All 92 captures were equal in every pixel. The draw, instance, index, upload
and byte counts and the camera hashes were equal too. The meshes were drawn in the same order. Their
numbers differ by one, because the texture now takes the first one.

The comparison above refused three cases.

- **Mapped meshes.** That Vulkan revision kept each mesh mapped. The startup profile,
  the mesh scenes of the focused profile and the host side of the placement profile
  expect an unmap before the first draw. They stop with `mapped while drawn` or
  `8 maps and 0 unmaps`. For current mesh storage on either renderer, follow the
  [storage checks](../../brain/Plans/Mesh-storage.md#checks).
- **`matched-unlit`.** `v0.2.1` ignores the alpha of a texel in the plain material.
  The new library uses it, so the driver uploads opaque texels. The pixels and counts
  are equal, but the hash of the uploaded texels differs.
- **`nearest` and `linear`.** The second frame of their check draws a texture with smaller levels.
  `v0.2.1` and `f2acce6` ignored these levels. The new library uses them, so this picture differs.
  The check of `nearest` stops with `1 native pipelines, expected 0`. Timed frames are not affected.

The report covers full and sparse quad scenes at 100, 1,000 and 10,000
objects with scalar, instanced and culled draws. It also covers the
1,023–1,025 splits, both reusable grids and a burst of eight small grid
mesh uploads. Mesh creation, texture and renderer startup, and process
working set appear separately from frame timing. Upload bytes count the
host mesh copy payload. The upload check does not measure GPU bus traffic.

Full runs default to 15 warmups and 100 measured frames per workload.
Automatic smoke checks use at most five pairs, 2 warmups and 3 measured
frames. Use `--smoke` for custom short controls. Keep `pairs × samples`
below 500 and `pairs × (warmup + samples)` below 575.

By default the command calibrates on five pairs of the baseline. It then
runs five baseline and candidate pairs in each of two independent blocks.
Pair members for each workload launch consecutively. Their order
alternates and flips in the repeat block. Leave the normal presentation
window focused. The fixture checks focus on every measured frame.

- Normal mode uses Vulkan FIFO or DXGI sync interval 1. Its block ends
  before the final completion wait.
  A short Vulkan run can end before the queue for the monitor is full. Its
  frames then do not wait for the monitor, and their median lies far below one
  refresh interval. Such a median says nothing about the speed. Look at two
  waits. `blocked` in `report.json` is the wait until the previous frame can be
  reused, and it is part of the frame time. The wait after the last frame is
  the difference between the last two numbers of `END` in the raw log. To see the
  pace after the start, repeat with `--smoke --warmup 15 --samples 12`. Keep
  the original verdict and the new result apart.
- Serialized mode uses Vulkan immediate or DXGI sync interval 0 with
  tearing. The frame completion wait occurs after every present. The
  completed-frame metric spans the start of the frame through the return
  from the explicit wait.
- Throughput uses the same unpaced presentation modes. It runs the
  measured block with ordinary slot reuse and waits for completion once
  at the end. Completed milliseconds per frame includes that wait.

The CPU interval starts at `begin_mode_3d` and ends after `end_mode_3d`.
The frame interval starts before `begin_frame` and ends after `end_frame`.
Independent clocks at the frame and 3D API calls bound both caller intervals.
Each revision takes the same six API readings and copies the actual camera's
12 scalars before projection. The driver hashes this copy after timing and
the report checks it against the workload camera for every frame.
Slot reuse includes recycling work and has a separate blocking-call
interval for the pre-submit slot wait. Explicit waits after submission
have distinct clock boundaries. The native submit and present intervals
measure host calls.
Vulkan has a separate acquire interval. DXGI has no separate acquire
operation. GPU duration requires GPU timestamps and is unavailable here.
Fence completion and CPU timing do not measure input-to-display latency.

Every profile publishes `calibration.json` before comparison timings.
For each required metric, the limit is the maximum of 0.05 ms, 5% of
the baseline median, and the nearest-rank 80th percentile of absolute
paired control differences. The control is unstable when this percentile
exceeds both 0.25 ms and 20% of the baseline median. The report retains
the maximum difference and all pairs. The rest of this paragraph describes
schemas 1 to 3 and 5. A slowdown must exceed the frozen
limit in the median and at least four fifths of pairs in both blocks.
A distinct candidate with a repeated slowdown beyond the frozen limit
is a regression even if the control is marked unstable. An unconfirmed
slowdown or a slowdown between identical revisions is inconclusive.
An unstable control also gives an inconclusive result when the repeated
regression rule does not apply. Improvement requires stable controls,
consistent pairs and a distinct candidate revision. The report suppresses
gain claims when the verdict is inconclusive.
Submit, wait, acquire and present intervals help diagnose where time moved.

Read `report.md` for each workload's medians and ranges across launches.
`report.json` gives the machine-readable verdict, per-launch median,
nearest-rank p95 and p99, min, max and spread. The run directory also
contains raw frame logs, images, host snapshots, builds and source archives.
Retain the entire directory. Use the replay command to validate it and
recompute the verdict without a GPU.

```powershell
python -B verification/benchmark.py compare --replay $run
```

Exit 0 covers a pass, a skip or a successful preview. Check the selected
profile and verdict before using a result. Exit 1 identifies a repeated
regression, exit 2 invalid or missing evidence, and exit 3 an inconclusive
comparison or a rejected qualification. For invalid evidence, inspect the named log or artifact. Fix
the cause and repeat the affected check in a fresh directory. For an
inconclusive required comparison, follow the applicable profile's retry rules.
For M12, preserve the original run and [confirm it once](#confirm-an-inconclusive-result).
For the original profile, restore desktop conditions and repeat calibration
and both comparison blocks. Missing GPU access, focus or a
requested presentation mode invalidates the run.

### Run the M12 profile

Ten pairs select the M12 profile. It accepts only 15 warmups, 100 samples and both backends.
Before schema 4, a full run with `--pairs 10` used the original rules. For those rules, pass
another pair count from 5 to 20. Such a run cannot certify R2b.

Two different revisions give a comparison.

```powershell
$run = "verification/runs/m12-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $candidate $run --pairs 10 --warmup 15 --samples 100 --full-reason "Compare the reference with the last R2 revision"
```

The run makes 1,820 launches plus 364 when the queue driver runs on both APIs.
Add `--dry-run` to see the profile first. The [key list](../compare/m12-metrics.tsv)
names the original 1,274 metrics and marks the 342 whose uncertainty blocks.
Schema 6 applies the pinned `quad-10000-full-reference` rules to each additional row
on each API, adding 16 metrics with 5 blocking uncertainty checks per row and API.
The runner pins the SHA-256 of the list and stores it in `plan.json`
before the first launch. It rejects evidence with a missing, added, renamed or repeated key.
To change the list, add a new schema.

The rules apply from top to bottom. The first match decides the result, so an unstable control
takes precedence over a gain that varies too much.

| Finding | Any metric | Metric whose uncertainty blocks |
| --- | --- | --- |
| The median and at least eight of ten pairs are slower than the limit in both blocks | Regression, blocks | Regression, blocks |
| The control is unstable, or one block median is above the limit | Inconclusive, reported only | Inconclusive, blocks |
| Every pair in both blocks is faster than the limit, but the gain varies too much | No slowdown, no gain claim | No slowdown, no gain claim |
| The gain repeats but is uneven, and at least one pair does not beat the limit | Inconclusive, reported only | Inconclusive, blocks |

A repeated slowdown blocks even with an unstable control.

The runner also counts normal frames longer than 1.5 refresh periods for each API and workload.
It uses the refresh rate in the log. More such frames than the baseline in both blocks is a regression.
More in one block is inconclusive and blocks. The counts are in `long_frames` in `report.json`.
These CPU intervals cannot show whether the display missed a refresh.

`blocking` in `report.json` lists every result that prevents a pass. The run passes only if the list is empty.

### Redraw the desktop during paced launches

Launches in `normal` mode wait for the display. On the comparison host, 12 to 44 percent of their frames returned
more than 1.2 ms early or late when nothing else on the desktop changed. With a small rectangle redrawn at every refresh,
it was 0 to 7 percent. So the runner draws such a rectangle itself.

The cause is not proven. The clock of the GPU drops while the desktop is still, and that is a credible part of it.
The same alternation also occurs at higher clocks. A changed presentation path or driver queue could
shift the CPU return times too. Nothing shows that the desktop skipped a composition.

The runner starts [one helper](../compare/redraw_window.py) for each schema 4 or 6 run that contains `normal` launches,
including focused runs and confirmations of that mode. The helper puts a rectangle of 100 by 100 pixels
into a corner of the primary display. It draws only while the launch in `normal` mode owns the foreground window.
Startup and placement runs, the other modes and schemas 1 to 3 do not use it.

Leave that corner free. The run ends as invalid if one of these things happens.

- Another window covers the rectangle, the display settings change, a drawing call fails or the helper ends early.
- The helper does not close its file, confirm the stop and end with exit 0.
- The redraws do not reach from before the first measured frame until after the last one.
- One pause is longer than 4.5 refresh periods.
- A launch misses more than three redraws, or more than one in 100 if it has over 400.
- The desktop was redrawn during a launch in another mode.

One failed launch ends the run. Do not repeat or replace it. Find the cause and start a new run.

`redraw.json` holds the run ID, the hash and settings of the helper, the rectangle, the display and one entry
for each launch. It keeps the exit code of the helper and the reason of a failure. `redraw.ticks` holds the time
of every redraw. Replay applies the same rules to them. It also checks the place of the rectangle and of each
benchmark window. It accepts only the helper file of its own runner, so replay a run with the revision that made it.
A confirmation must redraw the same corner of the same display as its original run.
A schema 4 or 6 run with `normal` launches but without this record is invalid.

Compare paced times only within one run. Never compare them with a run that was recorded without the helper.
A slowdown may stay hidden if it appears only with a still or irregular desktop, at low GPU clocks
or while frames wait for the display. The rules cover the measured frames, not the uploads before them.

### Qualify the method on one revision

Pass the same revision twice to test the method itself. The runner makes two separate clean builds.

```powershell
$qualification = "verification/runs/m12-qualification-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $baseline $qualification --pairs 10 --warmup 15 --samples 100 --full-reason "Qualify the M12 method on this host"
```

Calibration runs one binary twice and sets the limits. Both comparison blocks then run the two builds
against each other as fresh pairs. The verdict is `rejected` with exit 3 in these cases.

- A difference in either direction repeats beyond the limit on any metric.
- A metric whose uncertainty blocks has an unstable control or a block median outside its limit in either direction.
- One build has more long frames than the other. The same build having more in both blocks is a
  repeated difference. Any other excess is inconclusive.

A rejection on one API rejects the run. `build_identities` names both builds.
`launch_statistic_distributions_ms` keeps their results apart by block and side.
`noise_by_block_ms` compares the 80th percentile difference of one binary with that of two builds.

### Confirm an inconclusive result

First find the cause of the blocking uncertainty. Fix any regression before you confirm.
Then repeat the affected API and mode once.

```powershell
python -B verification/benchmark.py compare --confirm $run --backend d3d12 --mode serialized --full-reason "Confirm the slowdown that the small grid showed in one block"
python -B verification/benchmark.py compare --replay "$run/confirmations/d3d12-serialized"
```

The confirmation repeats calibration and both blocks for every matching workload, taking 300 launches plus 60 with the queue driver.
It runs the binaries of the original run and writes to `confirmations/<backend>-<mode>` inside that run.
Before launching, the command replays the original and compares the host settings.
Add `--dry-run` to stop after these checks and list the findings to confirm.
The confirmation stores hashes of the original plan, limits, launch records, host records and both `build.json` files.

Replay rejects a confirmation with missing launches, chosen pairs or launches copied from the original.
It also rejects one that is outside its folder, that started before the original finished
or whose original evidence has changed. `confirmations` may hold only folders named after an API and mode.
The command refuses to start if the folder exists, even after an interrupted attempt.
Keep that folder and ask the maintainer.
Replay cannot detect another confirmation that was made in a separate copy of the original run.
These checks find mistakes and later changes. They are no protection against someone who edits the evidence on purpose.

A confirmation never clears an uncertainty. If it shows no slowdown and no blocking uncertainty,
the verdict stays inconclusive with exit 3 until an explanation and an independent review clear the original.
A second inconclusive result goes to the maintainer. A repeated slowdown gives exit 1.
The original run keeps its verdict in every case.

## Check the comparison controls

Use a disposable checkout with local commits for driver controls. Use the
comparison command from the original checkout, with the disposable checkout
as the working directory. The command resolves both revisions there.
The named-argument and delayed controls belong to the reviewed driver
at `1c35f64`. Use that revision as the base for the control edits.

```powershell
$source = (Get-Location).Path
$runner = Join-Path $source 'verification/benchmark.py'
$controlBase = '1c35f6434e00d72c70fe5612fe8ee7f3fdf4080d'
$controls = Join-Path $source "verification/runs/issue-54/controls-$(Get-Date -Format yyyyMMdd-HHmmss)"
New-Item -ItemType Directory -Path $controls | Out-Null
git clone --shared --no-checkout $source "$controls/source"
git -C "$controls/source" switch --detach $controlBase
```

Change `mrknlib.draw_mesh(mesh, texture)` in
`verification/fixtures/large_mesh.jai` to
`mrknlib.draw_mesh(mesh = mesh, texture = texture)`. Commit that change
locally in the disposable checkout. Compare it to the control base
and confirm the input fingerprints, images, native work and timing
boundaries match.

```powershell
Push-Location -LiteralPath "$controls/source"
$syntax = (git rev-parse HEAD)
python -B $runner compare $controlBase $syntax "$controls/syntax" --smoke --renderer-change
Pop-Location
```

Add a new local commit in the disposable checkout inserting
`Win.Sleep(12);` immediately before `ok, error = mrknlib.end_3d();` in that driver.
Compare the new commit with the same control base. Expect exit 1 for the
repeated grid CPU regression. The comparison rejects this driver in a
release profile.

```powershell
Push-Location -LiteralPath "$controls/source"
$slower = (git rev-parse HEAD)
python -B $runner compare $controlBase $slower "$controls/slower" --smoke --renderer-change
Pop-Location
```

Start a separate disposable revision at `$controlBase`. Route the full
culled scene through the ordinary instanced draw, or prefilter the sparse
inputs before the draw. Compare the edit with `$controlBase`. Expect exit
2 before compilation. Unknown changes to scene inputs, call timing or
waits also require adapter review.

Use a copy of a completed evidence directory for replay controls.
Substitute a staged driver and update its saved hashes. Expect exit 2
for the changed source. Truncate a sample set, change the recorded
renderer, replace the candidate executable, or alter a captured RGB
pixel. Reuse a measured interval under another workload label or
substitute a candidate log body with baseline samples. Replay each
change separately. Expect exit 2 and a reason.

On separate copies, remove the compiler optimization flag, a shader
build command, a shader artifact receipt, a CPU load value, a GPU
driver version, or a launch command. Change one launch's direction
and replay it as well. Expect exit 2 for each fault. A moved evidence
directory still replays when the recorded executable and output paths
refer to the same original run directory and match the launch plan.

The Windows host snapshots, calibration publication and launch receipts use
Python's QPC-backed `perf_counter_ns()`. Replay uses the recorded counter
frequency to check each block against its launch receipt. Each block follows
the previous case and its final completion wait, including waits outside
the measured interval. The four sequential setup durations must fit between
process start and the first case, including for untimed image checks.

On a copy of a completed run, set the fourth duration on a short upload
launch's `SETUP` row to ten times the frequency on its `DEVICE` row.
Replay with `compare --replay` and expect exit 2 with a setup duration error.
For a new run, restore the original file, then lower a positive setup duration
by one tick and replay again. Expect exit 2 with a launch log digest error.
Receipts for plans with reviewed driver adapters record the SHA-256 of each
raw log after its process exits. Earlier plans can replay without a digest.
Replay the original evidence after the controls.

## Compare scenes with distinct meshes

The [distinct driver](../fixtures/compare_distinct.jai) holds 1,000 identical
indexed quads live throughout the timed cases. It uses the same texture,
camera, transforms, tints and draw order as `1000-full.bmp`. The driver
prepares the mesh assignment before measuring each case. Each of the six
cases makes 1,000 scalar calls.

| Handles used | Allocation positions, starting at one | Sequence |
| --- | --- | --- |
| 1 | 500 | Same mesh for every draw |
| 100 | 5, 15, …, 495, 506, 516, …, 996 | Cycle ten times |
| 1,000 | 1 through 1,000 | Visit each mesh once |

The diverse schedules have a mean allocation position of 500.5. Reverse
traversal reverses each cycle of mesh handles. Both directions submit the
objects in their original order. Alternate the order of the six cases
between pairs.

Before timing, inspect all six 800 by 600 captures and their untimed
`MESHES` records on each backend. Expect the reference RGB at all 480,000
pixels, 1,000 indexed draws of six indices and one instance, and the
prescribed mesh ID at every draw. Use `ALLOCATED` to map allocation positions
to actual IDs. The instrumentation records the mesh resolved and bound
beside each Vulkan or Direct3D 12 indexed command.

Each check capture follows a separate confirmed solid frame. Expect
RGB (231, 43, 197) and zero draws in every `-clear.bmp` frame. This visible
transition distinguishes the case from a previous frame with the same
reference pixels. The clear proof runs only during checks.

In the pending frame the driver queues all 1,000 draws, releases the first
mesh, creates a half-sized replacement, and tries the old handle again.
Expect the stale draw to fail and the pending capture to match the whole
reference. The next capture shows only the smaller replacement. Its
6 by 6 square covers columns 7 through 12 and rows 9 through 14. Check
`RETIRED` and the trace to confirm the pending frame used the retired ID
and the next frame used its new replacement ID.

For negative controls, copy an instrumented build directory and rebuild
the distinct driver there. Run its recorded `check` command with a fresh
output directory. Skip one object in `distinct-100-forward`. Expect 999
indexed draws and a missing quad. In a separate copy, use the slot-500 mesh
for every draw in that case. Expect 1,000 indexed draws, the same reference
RGB and a rejection for the native mesh IDs when parsing the evidence.
Restore the reviewed driver before timing. An edited driver also fails the
source provenance check in a normal comparison.

Read `cpu` for public queueing from before `begin_mode_3d` through `end_mode_3d`.
Read `mesh_validation` for the backend's queued-mesh validation at the start
of presentation. Read `recording` for command buffer or list reset through
native close, following slot wait, preparation and image acquisition where
applicable. Submission and presentation have separate clocks. All three
CPU intervals exclude startup and setup. Inspect the serialized and
throughput results alongside normal presentation.

Validating one mesh can start and finish on the same performance counter
tick. Schemas 3 through 6 accept equal validation ticks in `check` launches, where the
images and native mesh IDs establish the result. In schemas 2 through 6, normal,
serialized and throughput launches still require validation to advance the
clock whenever the frame submits draws. All five schemas reject reversed
validation ticks and recording that starts and ends on the same tick.

To check the rule, copy a completed schema 3 run. In the `distinct-replacement`
case of one `check` log, set the second `ENCODE` tick equal to the first.
Save the new SHA-256 of the log as `log_sha256` in its `launches.jsonl` receipt.
Replay the copy and expect the original verdict. Make the same edit to a
measured case in a normal, serialized or throughput log. Expect exit 2 with
`invalid native clock boundaries`. Repeat both edits on each backend.

For each backend, mode and traversal, subtract the same launch's reused
case from its 100- and 1,000-handle cases. The JSON report gives paired
differences and their range for the median, p95 and p99 of all three CPU
intervals. It keeps each block and each member of the pair. The contrast's
noise estimate is the nearest-rank p80 of the absolute differences between
the same-revision calibration pairs' deltas. Inspect the maximum calibration
difference as well. Check that any apparent cost repeats in both comparison
blocks and in both directions before attributing it to handle diversity.
The intervals include work by the renderer and native driver. Use the
results to decide whether a separate lookup investigation is warranted.

## Build the benchmark and record the host

Record the revision, tool versions and build commands. Keep the
[fixture](../fixtures/benchmark.jai) visible at 800 by 600 until it
closes. Use the same display, refresh rate and power settings on repeats.

```powershell
$backend = 'vulkan'
$run = New-Item -ItemType Directory -Path "verification/runs/issue-40/$(Get-Date -Format yyyyMMdd-HHmmss)-$backend"
$exe = ".\build\benchmark-$backend.exe"
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
Get-CimInstance Win32_OperatingSystem | Format-List Caption,Version,OSArchitecture
$env:PROCESSOR_ARCHITECTURE
Get-CimInstance Win32_Processor | Format-List Name,NumberOfCores,NumberOfLogicalProcessors
Get-CimInstance Win32_VideoController | Format-List Name,DriverVersion,CurrentHorizontalResolution,CurrentVerticalResolution,CurrentRefreshRate
powercfg.exe /getactivescheme
jaic --version
python --version
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/benchmark.jai -import_dir modules -o -exe $exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Benchmark build failed' }
Get-FileHash $exe
```

With Jacket 0.47.0, `-o` uses LLVM O2 without runtime checks or stack
traces. Use the same executable per renderer for image checks and timing.
Run the [shader checks](shaders.md) for the vertex input layout, the
[instance checks](instances.md) for ordering and mixed draws, and the
[frustum checks](frustum.md) for moving cameras and plane intersections.

## Check the six views

```powershell
$env:VK_LOADER_LAYERS_DISABLE = $null
$env:VK_INSTANCE_LAYERS = $null
$env:MRKN_D3D12_DEBUG = $null
if ($backend -eq 'vulkan') {
    $env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
    $env:VK_LAYER_VALIDATE_SYNC = '1'
    $env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
} else {
    $env:MRKN_D3D12_DEBUG = '1'
}
& $exe check $run.FullName > "$run\check.log" 2>&1
if ($LASTEXITCODE) { throw "Check $run\check.log" }
Get-Content "$run\check.log"
& $exe check $run.FullName instanced > "$run\instanced.log" 2>&1
if ($LASTEXITCODE) { throw "Check $run\instanced.log" }
Get-Content "$run\instanced.log"
& $exe check $run.FullName culled > "$run\culled.log" 2>&1
if ($LASTEXITCODE) { throw "Check $run\culled.log" }
Get-Content "$run\culled.log"
```

Expect the requested renderer, its loaded runtime, a consistent device
and format, seed 173 and `PASS benchmark check` in all three logs. The
reference checks six images. Both instanced paths check those six and
three split cases. Require identical RGB on both renderers at all
480,000 pixels in each image. The inputs use opaque, pixel-aligned
quads and nearest sampling. Each fixture also checks the expected
colors independently. Verify [diagnostics](renderers.md#inspect-diagnostics),
including Vulkan synchronization and object lifetime validation.
Investigate any warning, error or hazard before timing.

Open `100-full.bmp`, `100-sparse.bmp` and both files for each larger
size. Compare each with its `instanced-` and `culled-` counterparts. The
[scene](../fixtures/benchmark_scene.jai) uses one indexed
quad and one 2 by 2 texture. Each object has a fixed transform and
opaque tint. Count pixels from zero at the top left.

| Objects | Grid | Cell in pixels | Quad side in pixels | Visible full | Visible sparse | Reference draws | Unculled instanced draws |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 100 | 10 × 10 | 80 × 60 | 40 | 100 | 10 | 100 | 1 |
| 1,000 | 40 × 25 | 20 × 24 | 12 | 1,000 | 100 | 1,000 | 1 |
| 10,000 | 100 × 100 | 8 × 6 | 4 | 10,000 | 1,000 | 10,000 | 10 |

The camera looks down negative Z with a 90-degree vertical field.
At Z = -300 each world unit spans one pixel. In full view each square
sits in the center of its cell. In `100-full.bmp` the first covers
columns 20 to 59 and rows 10 to 49. Expect RGB (0, 116, 161) at
(20, 10) and (156, 116, 0) at (40, 10).

In sparse view the eye and target move right by 720 units. The last
80 columns of the full image must match the first 80 columns of
the sparse image. Expect background (17, 24, 39) everywhere else.
The visible counts follow from this geometry. All three paths accept
every object. The scalar reference and `instanced` send every object to
the GPU. The `culled` path calls `draw_mesh_instanced()` with `cull = true`.
Each invisible square in this scene lies entirely outside the view.
Expect culling to skip 90, 900 and 9,000 copies in the sparse views.
In full view expect the same draws and instances on both bulk paths.

The extra images per bulk path show the first 1,023, 1,024 and 1,025
objects in the 10,000-object grid. In `instanced-1023-full.bmp`,
expect background at (186, 61) and (194, 61). At 1,024 the first
pixel turns (185, 140, 231). At 1,025 only the next 4 by 4 square
appears, starting at (194, 61) with RGB (0, 237, 153).

To test a dropped tail in a disposable copy, assign
`objects[1024] = objects[0];` just before the bulk path selection
when `objects.count == 1025`. Build a separate executable and repeat
both bulk checks in fresh folders. Expect exit 1 and background
at (194, 61). Restore the original source and check again.

## Confirm presentation and draw counts

For Vulkan, use the API dump layer only on the bounded `trace` commands
below. Keep the layers enabled for the failure check. For Direct3D 12
use the same four `trace` commands under a graphics capture or log
native calls in a second disposable build as in the
[3D comparison](geometry.md#check-native-work-and-lifetimes).
Check `Present(1, 0)`, successful presentation and one queue submission
per frame after upload. Compare `DrawIndexedInstanced` counts and
arguments with the expectations below. Require zero start index,
base vertex and first instance. Check slot 1 for the 80-byte stride,
the same offsets and the same instance totals.

```powershell
if ($backend -eq 'vulkan') {
    $env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
    $env:VK_APIDUMP_DETAILED = 'true'
    $env:VK_APIDUMP_FLUSH = 'true'
}
$trace = Join-Path $run.FullName 'trace.log'
& $exe trace > $trace 2>&1
if ($LASTEXITCODE) { throw "Check $trace" }
Select-String -LiteralPath $trace -Pattern '^Vulkan |^Direct3D 12 |^100 full|^\s+presentMode:|^vkQueue|^vkDestroyInstance|^PASS|VUID|SYNC-HAZARD'
if ($backend -eq 'vulkan') {
    (Select-String -LiteralPath $trace -Pattern '^vkCmdDrawIndexed\(').Count
}
& $exe trace 1000 > "$run\reference-1000.log" 2>&1
if ($LASTEXITCODE) { throw 'Reference trace failed' }
& $exe trace instanced > "$run\bulk.log" 2>&1
if ($LASTEXITCODE) { throw 'Instanced trace failed' }
Select-String -Path "$run\bulk.log" -Pattern '^\d+ (full|sparse)|^\s+instanceCount:|^vkQueuePresentKHR|^PASS'
& $exe trace culled > "$run\culling.log" 2>&1
if ($LASTEXITCODE) { throw 'Culling trace failed' }
Select-String -Path "$run\culling.log" -Pattern '^\d+ (full|sparse)|^\s+instanceCount:|^vkQueuePresentKHR|^PASS'
```

Check `vkCreateSwapchainKHR` for `VK_PRESENT_MODE_FIFO_KHR` at
800 by 600. Match the renderer to `check.log`. Expect 100 indexed
draws of six indices and one instance each in `trace.log`. In
`reference-1000.log` expect 1,000 such draws. In each log check two successful
`vkQueueSubmit` calls, one for the initial texture upload and one
for the frame. Confirm one successful `vkQueuePresentKHR` and clean
shutdown. Check validation again.

In `bulk.log` group `vkCmdDrawIndexed` by present. Expect nine frames
and 28 draws with six indices and `firstInstance` zero. Read the actual
`instanceCount` of each draw. For both full and sparse, expect one draw
of 100, one of 1,000 and nine of 1,024 followed by 784 at 10,000.
The final three frames must use 1,023, 1,024 and then 1,024 plus 1.
On each split check that the instance buffer binding advances by
81,920 bytes (1,024 records at 80 bytes each). Confirm one upload
and nine successful frame submissions and presents.

Repeat those checks in `culling.log`. Expect 19 draws over nine
frames. Only the sparse draws change. Read one draw of 10, one of
100 and one of 1,000 instances in their respective frames. The first
two frames with sparse views still use one draw each. Only
`instanceCount` reveals the reduction there.

Check binding 3 for an 80-byte stride and `VK_VERTEX_INPUT_RATE_INSTANCE`.
Multiply that stride by the total instances per frame. At 10,000
objects in sparse view, expect 800,000 bytes of instance data in
`bulk.log` and 80,000 in `culling.log`. These totals describe the
records addressed by the draws. Buffer capacity and memory traffic
can differ.

As a negative control, replace `cull = path == .CULLED` with `cull = false`
in a disposable fixture. Rerun `trace culled`.
Expect 100 and 1,000 instances in the first two sparse frames.
Expect exit 1 at 10,000 sparse with ten draws instead of one.
Return to the original binary before measuring.

## Measure without tracing

The fixture rejects timing with diagnostics enabled. Leave them on
for the three failure checks. Expect exit 1 and either
`clear VK_INSTANCE_LAYERS before timing` or
`clear MRKN_D3D12_DEBUG before timing`. Then clear both variables
and inspect a single frame from the original binary.

```powershell
& $exe time
if ($LASTEXITCODE -ne 1) { throw 'Expected rejection with layers enabled' }
& $exe pair reference
if ($LASTEXITCODE -ne 1) { throw 'Expected paired timing to reject layers' }
& $exe visibility instanced
if ($LASTEXITCODE -ne 1) { throw 'Expected visibility timing to reject layers' }
$env:VK_INSTANCE_LAYERS = $null
$env:MRKN_D3D12_DEBUG = $null
$env:VK_APIDUMP_DETAILED = $null
$env:VK_APIDUMP_FLUSH = $null
$env:VK_LAYER_VALIDATE_SYNC = $null
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = $null
$env:VK_LOADER_LAYERS_DISABLE = '~all~'
if ($backend -eq 'vulkan') { $env:VK_LOADER_DEBUG = 'layer' }
& $exe trace > "$run\loader.log" 2>&1
$env:VK_LOADER_DEBUG = $null
if ($LASTEXITCODE) { throw "Check $run\loader.log" }
Get-Content "$run\loader.log" -Tail 20
```

On Vulkan, expect only the application, loader and driver in the
instance and device call stacks. The loader can warn about layers
that it disabled. On Direct3D 12, expect no debug layer or fence
logging. Confirm the same device and format as before.
Pause other workloads, including compilations and captures. Turn off
overlays. Run the timing commands without loader diagnostics.

Run one process at a time. For each comparison, start the first
order on Vulkan, then Direct3D 12. Start the reverse order on
Direct3D 12, then Vulkan. Keep the CSVs separate by renderer.

```powershell
& $exe pair reference | Set-Content "$run\reference.csv" -Encoding UTF8
if ($LASTEXITCODE) { throw 'Reference-first timing failed' }
& $exe pair instanced | Set-Content "$run\instanced.csv" -Encoding UTF8
if ($LASTEXITCODE) { throw 'Instanced-first timing failed' }
& $exe visibility instanced | Set-Content "$run\instanced-first.csv" -Encoding UTF8
if ($LASTEXITCODE) { throw 'Unculled-first timing failed' }
& $exe visibility culled | Set-Content "$run\culled-first.csv" -Encoding UTF8
if ($LASTEXITCODE) { throw 'Culled-first timing failed' }
```

After all eight processes finish, run both reports in each session.

```powershell
python verification/benchmark.py "$run\reference.csv" "$run\instanced.csv" | Tee-Object -FilePath "$run\summary.txt"
if ($LASTEXITCODE) { throw 'Invalid paired run' }
python verification/benchmark.py --visibility "$run\instanced-first.csv" "$run\culled-first.csv" | Tee-Object -FilePath "$run\visibility.txt"
if ($LASTEXITCODE) { throw 'Invalid visibility run' }
```

Each process writes both paths to one CSV after timing. Rounds 1 and 3
use increasing counts, full then sparse. For each view, the named path
runs first and the other follows immediately. Round 2 reverses both
the case order and the path order. Each pair shares one array of
transforms and tints and one camera. Each path gets 15 warm-up frames
and 90 measured frames per view.

To reproduce the [#31 reference](https://github.com/markinspencer/mrknlib/issues/31)
alone, run the original commands under the same settings.

```powershell
$csv = Join-Path $run.FullName 'samples.csv'
& $exe time | Set-Content -LiteralPath $csv -Encoding UTF8
if ($LASTEXITCODE) { throw "Timing failed. Check $csv" }
python verification/benchmark.py $csv
if ($LASTEXITCODE) { throw "Invalid run. Check $csv" }
```

## Read the report

Keep all 6,480 measured frames per comparison, including outliers.
The reference-only command produces 1,620. The report checks the
order, IDs, settings, counts, renderer, counter frequency and intervals.
Paired CSVs add `path` and `accepted` to the reference format.

- `submissions` counts successful API calls, one `draw_mesh` per object
  or one bulk call for the entire array.
- `accepted` counts the objects in those calls. It equals `objects`
  even in sparse views. Use the trace to verify actual instance counts
  and queue submissions.
- `native_draws` comes from `frame_stats()` after `end_frame(owner)`.
- `submission_ticks` measures elapsed CPU time to queue the scene in
  mrknlib from just before `begin_mode_3d` through `end_mode_3d`. It includes
  the API calls, checks and call counting. It also covers the object
  loop in the reference path.
- `frame_ticks` runs from just before `begin_frame` through `end_frame`.
  It includes that CPU interval plus backend command recording, waits,
  queue submission and the presentation call. FIFO pacing can dominate
  this interval. GPU duration and time to scanout are unavailable.

Both intervals exclude scene preparation, event polling, temporary
storage reset, statistics collection, captures and output. Convert
Windows performance counter ticks to milliseconds with
`1000 × ticks / frequency`.
For each interval in a round, sort the 90 samples. The median averages
ranks 45 and 46. Nearest-rank p95 is rank 86. For each statistic
`spread` is the highest minus the lowest across all rounds for one path.

Rounds 1 through 3 come from the first process, 4 through 6 from the
second. For each view and statistic, `--visibility` subtracts the
unculled instanced time from the culled time in each round. The original
pair report subtracts the scalar time from the instanced time. Inspect
the minimum, median and maximum of those six differences. Positive
values in the full visibility comparison measure the cost of checking
every object when none can be skipped.
Check whether the sign changes with run order. Investigate differences
larger than the observed spread. Keep raw CSVs, summaries, settings,
validation logs, traces and images together.
A lower draw count alone cannot establish a frame-time gain.

Keep the two renderer reports separate. Compare median and p95 CPU
and frame times by object count, view and path. Record the presentation
mode and run-to-run spread. Neither API measures
GPU duration here. Treat a difference as a result for that host and
workload. Pairing a Vulkan first CSV with a Direct3D 12 second CSV
must fail with `renderer or timer frequency changed between processes`.

Remove the last row from a copy of the second paired CSV. Repeat the
report with that copy. Expect a nonzero exit with a missing frame and
no summary. Passing the same first file twice must also fail on path
order. Confirm the originals still pass. Close the session
to clear the layer overrides. Start a fresh session before repeating
the full guide. Keep local evidence out of Git.
