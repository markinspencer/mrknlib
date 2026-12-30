# Benchmark verification

For [R2](../verification/scenarios/release-2.md), verify Vulkan behavior and
frame timing. Use focused checks and optional Vulkan smoke runs. Defer all
full runs, repeat blocks and performance claims to
[R2b](Plans/Release-2b.md). Keep existing reports with their original verdicts.
An unusable slowdown or resource failure still blocks R2. R4 ends
[without a full run](Plans/Release-3-4.md#what-waits).

When a full comparison is in scope, first name the performance question
or requirement it answers. During iteration, run focused correctness checks.
Inspect rendered output on every affected backend. Use a short smoke run to
exercise the comparison or reproduce an obvious slowdown. A smoke run cannot
establish a performance gain or rule out a regression.

A changed file alone cannot establish the cost of a change. Use the
[comparison command](../verification/scenarios/benchmark.md#compare-revisions)
with `--renderer-change` to skip routine timing or run a smoke check.
Investigate suspicious results with a focused reproduction.

Reserve full runs for mandatory task, phase or release checks, a confirmed
regression or its repair, performance-critical changes such as GPU storage
or synchronization, and performance claims. Record the reason before launch.
Follow the [comparison requirements](Plans/Release-2.md#performance-comparisons),
including every required baseline and repeat. Resolve noise or mismatched
work before drawing conclusions.

For review, recompute results from saved samples when possible. Reuse evidence
only if it covers the required revision, inputs, workloads and environment.
Run fresh measurements whenever required or when the evidence is uncertain.

## Local observation

On 2026-12-22 on Windows x64, a full Vulkan and Direct3D 12 comparison of a
revision against itself took 60.3 minutes and was inconclusive. It used 15
warmup and 100 measured frames per workload. A separate smoke run with 2
warmup and 3 measured frames took 7.4 minutes and caught an intentional
slowdown. Both used five pairs per block. These times describe the cost of
two different checks. They do not measure a renderer speedup.

To recheck these estimates, match the backends, pairs, warmup and sample
counts in each original `plan.json` to the verdict in its `report.md`.
Subtract the plan's UTC last-write time from the report's, then divide the
seconds by 60 and round to one decimal place. The full run spanned
21:58:59.830 to 22:59:17.099 UTC and the smoke run spanned 23:33:20.355 to
23:40:46.905 UTC. Copied or regenerated files can lose these timestamps.
For a new estimate, time the next required run from plan creation to report
completion and record the workload and host conditions.

## Windows preflight and interpretation

On 2026-12-22, the earlier runner on Python 3.12 for Windows mixed
`monotonic_ns` receipt times with QueryPerformanceCounter samples, placing real
samples outside their launch receipts. Use short real samples on each supported
Python clock path before long runs. Compare setup, samples and final waits
against the matching process clock after conversion to common units, using
`perf_counter_ns` consistently, and reject cross-launch copies.

Verify a contrasting frame before identical captures and trace ordered IDs in
untimed checks. On Vulkan and Direct3D 12, 999 draws lost 144 pixels, while
reusing one ID in place of 100 preserved every pixel. Recheck the controls by
dropping the final draw and substituting one ID in the 100-handle case.
Pixel equality alone cannot establish distinct work.

Keep builds separate as well as paired differences. Calibration uses the
baseline binary twice. On the same Windows host, serialized Direct3D 12 queueing
for 1,000 distinct forward handles versus one reused handle measured roughly
48 versus 94 microseconds across two same-revision builds, even with a
calibration p80 disagreement of 3.30 microseconds. Fresh builds produced
roughly 47 to 50 microseconds for forward queueing. Recheck per-build
within-launch medians with separate comparisons and repeats. These measurements
cannot isolate a lookup. Follow the [benchmark scenario](../verification/scenarios/benchmark.md)
for the required comparisons.

On 2026-12-23, a short Windows Vulkan check-mode distinct-replacement run
matched all 480,000 pixels and native ID 1001, but adjacent ENCODE ticks were
equal. Read the raw row and report together to distinguish invalid clock
samples from valid work. Retain the invalid verdict and verify candidate
images and counters separately. This does not waive timing requirements.
R2 does not retry full comparisons.

## Before a long run

Measure the noise of a short paced session first. On 2026-12-25 the first
same-source run of M12 took 2 hours 28 minutes and failed on two paced
`frame.p95` rows. Median noise of that metric over 30 workloads was 0.87 ms on
Vulkan and 1.63 ms on Direct3D 12, against 0.13 to 0.39 ms in archived runs of
the same host. Two sessions of ten minutes with five pairs measured 0.15 and
0.16 ms once the
[desktop was redrawn](../verification/scenarios/benchmark.md#redraw-the-desktop-during-paced-launches).
They could have come before the long run.

Allow two and a half hours for each comparison with ten pairs per block on
both APIs, 1,820 launches on 2026-12-26. The same-source run comes on top.

Stop the builds and tests of every other agent before a timed run. On the same
host two startup trials resolved all 36 rows and still did not count. Other
processes had used 2.29 processor cores, above the limit of 2.0 in
`verification/compare/startup.py`. A later control failed the same way at 2.25
and 2.69 cores. The run is invalid when outside load averages at least 2.0
cores over ten consecutive timed launches. In `report.json`, check
`outside_load_cores` for a completed run or `reason` for an invalid run.

## Suspect the place of the code first

On 2026-12-29 the queue times of shapes, text, sprites and single meshes changed by up to 0.4 ms per frame, although the code of
those calls had not changed. The compiler had only placed it elsewhere in the program. Several reviews spent time on such rows. Before explaining a
small slowdown, build both revisions with unused functions of a few sizes, as the
[benchmark guide](../verification/scenarios/benchmark.md#compare-queued-draws) describes.

Next, try `inline` on the changed procedure. On 2026-12-29 a change in `text_corners` made submitting long texts about 0.06 ms
per frame slower on Vulkan. The same code with only `inline` added was about 0.08 ms faster than before the change. Six runs of
one variant lay within 0.03 to 0.07 ms. The cost of the new calculation alone was not measured. Build this variant before you
take a calculation out.

## Time a faster loop in every kind of optimized build

On 2026-12-29 a new sound filter was 1.4 to 4 times as fast with `-o` and passed all checks. Two reviews in a row then found builds that it made slower.
With `-od`, `-O1`, `-O2` and `-O3`, which keep runtime checks, most stereo cases took 1.2 to 2.2 times as long as before. In build programs with `.OPTIMIZED_SMALL` or level 3
and the checks off, 200 stereo sounds at pitch 1.5 took about 23 instead of 6 ms for a block of 512 frames, which lasts 11.6 ms at 44,100 Hz. The vector code
is only fast if the compiler puts its small procedures into the loop. When you make a hot loop faster, time it with `-o`, `-od`, `-O2`, the default build and `.OPTIMIZED_SMALL`.
Code that needs certain settings can ask for them, as `use_vectors` in `modules/mrknlib/resampler/filter.jai` does.

## Judge a change by a dozen pairs of builds and by the calls that games use

On 2026-12-30 a faster path for sprites was first rejected, because one animated scene took 5% longer. The old code alone moved that scene by the same amount
when unused calls were added. Then the change passed over five pairs of builds, and a review still found sprites from a sheet 7 to 9% slower under a camera.
The comparison had no sprites from a sheet under a 2D camera, and one set of five pairs showed only 2.6%. Compare a change of the renderer over at least twelve pairs of builds that differ only in unused
calls. Count a scene as slower if the median is more than 3% higher and nine of twelve pairs agree. Include sprites from a sheet, a camera and turned sprites. The
[results beside raylib](Plans/Speed.md) name the scenes.

## Take the time without probes

On 2026-12-30 the programs that also read processor clocks took up to half again as long as the same scene without them, or up to a fifth less, because the probes changed
where the compiler placed the renderer. In one process, a scene also changed how the graphics driver treated the next one. Take the frame time from a program without probes,
with one process for each scene, as the [comparison with raylib](../verification/scenarios/speed.md) does. Use probes only to explain it.
