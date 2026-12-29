# Compare R2 features and mesh placement on Windows

Use this guide for the features that the [graphics benchmark](benchmark.md) does not draw.
It covers three focused comparisons and one experiment with the memory of the mesh.

| Run | API | Baseline | Workloads | Launches | Time |
| --- | --- | --- | --- | ---: | ---: |
| F1 | Vulkan | #70, `5f35e98` | All nine features | 1,638 | 35 min |
| F2 | Direct3D 12 | #93, `f2acce6` | All nine features | 1,638 | 30 min |
| F3 | Direct3D 12 | #70, `5f35e98` | `caller-motion`, `caller-scene-white` | 364 | 7 min |
| Placement | Both | The same revision | `grid-unlit`, `grid-tiled` | 496 | 8 min |

The times are estimates from short runs on the R2 host. They include both builds.
`5f35e98` cannot draw the other features on Direct3D 12. F3 therefore draws only the two callers that it supports.

| Workload | Content |
| --- | --- |
| `caller-motion` | Sprite and text of the external timing example |
| `caller-scene` | Solid quad, textured quad, four copies and text of the external scene example |
| `caller-scene-white` | The same scene with an explicit white texture |
| `matched-lit`, `matched-unlit` | 1,025 copies of one mesh in two draws, with and without light |
| `nearest`, `linear`, `trilinear` | Three copies of a floor with each texture filter |
| `grid-lit`, `grid-unlit` | One draw of the large grid with 9,289,740 indices, with and without light |
| `grid-tiled` | 64 copies of the small grid. It has almost the same triangle count and 64 times less mesh data |

`matched-lit` and `grid-lit` need the calls for lit meshes, which are gone since #123. If one side does not have them,
the run leaves out both rows and [names them in the report](benchmark.md#compare-with-revisions-that-have-calls-for-lit-meshes).
F1 and F2 then draw seven features in 1,274 launches.

Earlier Vulkan revisions that keep each mesh mapped stop with `mapped while drawn`.
The placement experiment below assumes host memory as the starting point.
Both renderers now stage static meshes by default. For #57 and #58 use the
[storage checks](../../brain/Plans/Mesh-storage.md#checks). [The comparison with v0.2.1](benchmark.md#compare-v021-with-the-raylib-calls)
lists what else stays refused.

## Prepare the desktop

Follow the [comparison setup](benchmark.md#compare-revisions).
Start the command from a terminal that has the focus. Windows lets only the active program pass the focus on.
A run that starts in the background stops in its first normal launch with `Missing foreground presentation`.
Leave the computer alone until the command finishes.
The runner [redraws a corner of the desktop](benchmark.md#redraw-the-desktop-during-paced-launches) during F1, F2 and F3.

## Run a focused comparison

Give the baseline from the table. The command refuses another baseline or API.

```powershell
$baseline = '5f35e98644538c5605a997f8dac5d232e8dcb4ba'
$candidate = (git rev-parse HEAD)
$run = "verification/runs/focused-F1-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $candidate $run --profile focused --run F1 --full-reason "Compare the R2 features with the last R2 revision" --dry-run
```

Check the preview, then remove `--dry-run`. For F2 use `f2acce6beb6f5f2b6fe2103635ef2cbc980af16f` as the baseline.

A full run has exactly 10 pairs, 15 warmups and 100 samples in normal, serialized and throughput mode.
It first checks both builds without timing. That check compares every pixel of two frames and traces their indexed draws.
Then it times calibration and two blocks.

Every launch counts its native allocations, maps, copies, bytes, bindings and draws in each stage, warmup included.
Only the known uploads, the writes of each frame and one copy of the mesh before measuring may appear.
A trace adds the memory of the mesh to each indexed draw. Timed launches trace only their last warmup frame.
In the measured frames only the counts are checked. Plain draws, such as sprites and text, are counted but never traced.

The counters cover every Jai file below `modules/`. A module that loads a file from another place stops the build.
Review these exceptions by hand, because the counters do not see them.

- Modules that come with the compiler and are imported by name, such as `Basic`
- Code that a module generates while it is compiled
- Writes to memory that stays mapped

Replay a saved run without a GPU. The folder may be moved.

```powershell
python -B verification/benchmark.py compare --replay $run
```

## Read a focused result

The [rules of the M12 profile](benchmark.md#run-the-m12-profile) decide. A slowdown that repeats in both blocks
blocks on every metric. Uncertainty blocks only on five metrics of each workload.

| Mode | Uncertainty blocks on |
| --- | --- |
| Normal | `frame.p95`, `frame.p99` |
| Serialized | `completed_frame.median`, `cpu.median` |
| Throughput | `completed_ms_per_frame` |

F1 and F2 have 144 metrics each, 45 of them with this extra check. F3 has 32 and 10.
The keys are fixed in [focused-metrics.tsv](../compare/focused-metrics.tsv). A missing or extra key makes the run invalid.

If the renderer sources of both F2 revisions are equal, F2 shows only the noise of the method.
It still records the cost of each feature.

An inconclusive F1, F2 or F3 can be [confirmed once](benchmark.md#confirm-an-inconclusive-result) for its API and mode.

### Costs of optional features

`report.md` ends with one table for each build. It states the API, the side and the revision.
Rows with `minus` give the extra cost of a feature. The runner subtracts two launches of the same pair and side.

- `matched-lit minus matched-unlit` and `grid-lit minus grid-unlit` show the cost of light.
- `linear minus nearest` and `trilinear minus nearest` show the cost of a filter.

Draw time, creation time, memory, copied bytes and pipelines have separate columns.
`trilinear` needs a texture with mipmaps, so its creation time and memory differ too.
These costs never change the verdict. They tell a caller what a feature costs.

## Run the placement experiment

It answers one question. Does the large grid spend its frame time on moving mesh data to the GPU?
**This profile is not qualified, and no current task needs it.** A [study](../../brain/Plans/Mesh-storage.md#what-the-study-showed) measured the gain directly.
What follows describes the tool. The [checks of the storage plan](../../brain/Plans/Mesh-storage.md#checks) decide about #57 and #58.

```powershell
$revision = (git rev-parse HEAD)
$run = "verification/runs/placement-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $revision $revision $run --profile placement --full-reason "Test whether mesh transfer limits the large grid" --dry-run
```

Both sides use the same revision and get separate builds. The experiment uses host memory for the baseline.
The candidate copies each mesh once into device memory before it draws. Calibration compares host with host.
The plan, both builds and every launch record name the placement.
Every launch is rejected if a traced draw uses the wrong kind of memory. In a timed launch that is the last warmup frame.
The measured frames may not allocate or copy anything. The launch is also rejected if the host side copies the mesh
or the device side does not copy it exactly once. The run is invalid if one memory type is device-local in only some draws.

The run has serialized and throughput launches. It has 40 metrics, 12 of them with the extra check for uncertainty.

### Bus counter

Eight separate launches with 1,500 frames read the NVIDIA counter for data that the GPU receives.
They run after the untimed checks and before the first timed launch, so the counter never runs during a timed launch.
Every sample is saved next to the log as `.bus.json`. Only samples inside the measured frames count.

**The counter shows only high or near idle.** On the R2 host it reads about 1.6 times what the bus can carry.
Never use it as a rate or a byte count. The limit between the two levels is a median of 1 GB/s.
The library returns each reading as an unsigned 32-bit number. A saved sample outside that range makes the run invalid.

`unavailable` means that nothing is known about the bus. The report gives the reason, such as a missing NVIDIA library,
a counter on another GPU or no sample inside the frames. It never means idle.

### What each result means

The report draws a conclusion only if the verdict is `pass`. While anything blocks, it says `No conclusion` with the
verdict and the number of blocking findings.

In a passing run the large grid decides, with the serialized `completed_frame.median`.

| Device against host | Bus with host memory | Bus with device memory | Conclusion for this API |
| --- | --- | --- | --- |
| Faster | High | Near idle | Mesh transfer limits the frame. Keep host memory as the reference and start staging |
| Faster | Unavailable on either side | | Placement matters. Transfer is the likely cause but was not measured |
| Faster | Any other pair of levels | | Contradiction. Check the memory kind and the counter before any claim |
| Not slower | Any | Any | No conclusion. Every pair is faster, but the gain is too uneven to count |
| No difference | High | Any | Data moves but does not limit the frame. This API cannot show a gain |
| No difference | Near idle | Any | Data is not read again each frame. This API cannot show a gain |
| No difference | Unavailable | Any | The bus was not measured. This API cannot show a gain |

If the device side is slower, the verdict is a regression. Look for the wrong memory, eviction or a power state.
`Not slower` stands for the M12 result `no-slowdown`. The run can still pass, but it shows no limit for this API.

- `grid-tiled` explains the result and does not decide it. If only the large grid gets faster, the amount of
  different mesh data matters. If both get faster, small meshes that are drawn often will gain too.

The verdict and the exit code follow the M12 rules for all 40 metrics. A blocking finding withholds every gain,
even if the large grid is clearly faster.
This experiment has no confirmation, because `--confirm` needs two revisions.

The runner records the memory type or heap type of each traced draw and whether it is device-local.
It does not record the full table of memory types, the heap sizes or the memory budgets. Save them once with the run.
Use the text output of `vulkaninfoSDK` for Vulkan, because `--json` leaves out the heaps and memory types.
Use `IDXGIAdapter3::QueryVideoMemoryInfo` for Direct3D 12.
Then compare the recorded types with that table by hand.

## Check that everything works

`--smoke` replaces `--full-reason` and runs 5 pairs with 2 warmups and 3 samples. A placement smoke can use one `--backend`.
A smoke is never evidence for a cost or a gain, so its report withholds gains and gives no conclusion about placement.
It is often inconclusive. It can even report a regression in `long_frames` between equal renderers.
On Direct3D 12 the second measured frame of a smoke is often long, probably because the presentation queue is still
filling. A full run with 15 warmups did not show it.

Run the smokes after a change to the focused driver, the native counters, the placement sources or these profiles.
Each of these faults has to end with exit 2.

| Fault | Message |
| --- | --- |
| Baseline or API of another run | `F1 needs the baseline 5f35e98…` or `F1 runs on vulkan` |
| No reason for a full run | `needs --full-reason` |
| A metric is missing or extra | `missing metric keys` or `unexpected metric keys` |
| A draw is missing or extra | `wrong native indexed work` or `native indexed_draws` |
| An upload is missing or extra, warmup included | `native maps`, `native copies` or `native copied_image_bytes` with the stage |
| Native counts and bytes do not fit together | `native counts and bytes contradict each other` |
| A count is lower than in the stage before | `a native counter went back` |
| An indexed draw without its vertices or indices | `without bound vertices and indices` |
| A draw from memory that the launch did not allocate | `expected one of the` with the number of allocations |
| A module loads a file that is not counted | `which the native counters do not cover` |
| Swapped placement in the plan | `needs a host baseline and a device candidate` |
| Wrong placement in a build or a launch record | `names a different mesh placement` or `the receipt names host memory` |
| Mesh in the wrong memory | `the device side draws from host memory` or `contradicts device memory` |
| One memory type with two flags in a run | `device-local in some draws of the run but not in all` |
| Mesh copied on the host side or not copied on the device side | `side copied` |
| Changed or lost bus samples | `missing or changed bus samples` |
| Negative, invalid or too large bus samples | `bus samples are not unsigned counter readings` |
