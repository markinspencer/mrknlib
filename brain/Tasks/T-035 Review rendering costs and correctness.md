---
status: Complete
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-034]
owner:
question:
reviewer:
---

## Outcome

An independent reviewer can reproduce the claimed savings and their limits.

## Scope

Compare the reference and optimized paths with identical scenes, settings and visibility. Do not infer faster rendering from draw counts alone.

## Acceptance checks

- [x] Repeat paired runs at each workload size. Check images, visible counts, native draws and median and p95 times against recorded variance.
- [x] Investigate regressions outside the observed noise. Retain the simpler path when an optimization lacks a defensible benefit and document the decision.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Milestone seven passed at becce0b on Windows Vulkan. Keep the three mesh calls.

## Progress and verification

### Independent verdict

m7_windows, m7_numbers and m7_design passed
`becce0bc855e809e4dd5ab7328c17cef22bdefee` against the M6 baseline
`66d5769583f70bd97114f61883945105218fcce4`. See the local
`verification/runs/T-035/` records in `native/verdict.txt`,
`offline/verdict.txt` and `design/verdict.txt`. All three exports
matched the 172 tracked files. No blocking findings.

### What to keep

Keep `draw_mesh` as the simple path for individual objects.
Use `draw_mesh_instances` for copies sharing a mesh and texture.
The optional `draw_mesh_instances_in_view` trades CPU work for
fewer offscreen vertices. It leaves the unculled path available
for fully visible sets. Keep both choices explicit. The same
executable produced the measurements below. They establish no
general frame-rate improvement.

### Reproduce the review

Follow [benchmark](../../verification/scenarios/benchmark.md),
[mixed ordering](../../verification/scenarios/instances.md) and
[frustum](../../verification/scenarios/frustum.md) from a clean
checkout. Local evidence is under `verification/runs/T-035/`.
Windows 11 x64 build 26200, Core i7-9700K, GeForce RTX 2060 driver
32.0.16.1088, Vulkan BGRA8 UNORM at 800×600, FIFO on a 60 Hz
desktop, 100% scale. Jacket 0.47.0 `-o`, seed 173. The benchmark
hash starts with `2ECEC405`. Validation and API dumps were off
for timings. The 10 MHz performance counter measured CPU queueing
from `begin_3d` through `end_3d` and frame time from `begin_frame`
through `end_frame`, including recording, waits and presentation.

Each comparison used two processes with opposite starting orders
and three rounds, reversing case and path order in the second
round. Each case used 15 warm-ups and 90 measured frames per path.
The two comparisons and a separate reference run yielded 14,580
measured frames. See `native/proof/` for five CSVs and
`offline/pair.md`, `offline/visibility.md` and `offline/time.md`
for absolute medians, p95s and variation by case.

Each cell gives the median paired change in the round median / p95
in ms. Instancing compares bulk with scalar draws. Culling compares
filtered with unfiltered bulk. Negative numbers mean the measured
interval was shorter.

| Count and view | Instancing CPU | Instancing frame | Culling CPU | Culling frame |
| --- | ---: | ---: | ---: | ---: |
| 100 full | −0.001400 / −0.001300 | −0.025500 / +0.010000 | +0.000700 / +0.000650 | −0.003250 / +0.001050 |
| 100 sparse | −0.001400 / −0.001450 | +0.006525 / +0.046300 | +0.000650 / +0.000650 | −0.017700 / −0.028650 |
| 1000 full | −0.014150 / −0.072350 | −0.042900 / −0.012400 | +0.007075 / +0.007300 | +0.021650 / +0.029100 |
| 1000 sparse | −0.014100 / −0.071950 | +0.040050 / +0.037150 | +0.006225 / +0.006000 | +0.013150 / +0.064150 |
| 10000 full | −0.064925 / −0.033750 | +0.115850 / −0.303600 | +0.069925 / +0.199900 | −0.017675 / +0.000850 |
| 10000 sparse | −0.064725 / −0.027600 | +0.097500 / −0.358700 | +0.058725 / +0.040000 | −0.002500 / +0.067450 |

### Variation and limits

- CPU queue medians fell in all 36 instancing pairs and rose in
  all 36 culling pairs. In T-033 the isolated 10,000-object bulk
  queue took longer. Both paths shifted to lower absolute times
  here. At 10,000 full the unculled bulk median of round medians
  was 0.39325 ms here and 0.39253 ms in T-034. T-033's separate
  diagnostics found savings in recording and sensitivity to load.
  Different builds and host conditions prevent attributing the
  difference to a single cause.
- At 10,000 full, instancing raised the frame median in all six
  rounds. The paired increase of 0.11585 ms exceeded both paths'
  median spreads of 0.10320 and 0.04660 ms. Frame p95 and within-round
  standard deviation fell in all pairs. Longer and shorter intervals
  tended to alternate. Across 540 frames per path, mean times were
  16.65412 and 16.65357 ms. The median paired change in means was
  +0.00254 ms, ranging from −0.02496 to +0.02275. The observed
  distribution shift is compatible with FIFO pacing. See
  `native/jitter.log` and `offline/pacing.log`.
- The only frame over 25 ms took 32.8062 ms in the 1,000 sparse
  culled case. Queue time was 0.0402 ms. The next frames took
  19.0559 and 1.5124 ms. Retained all samples. GPU time and
  scanout duration were unavailable.

### Pixels and work

All 12,142,592 independently checked pixels matched, including
the six T-032 scenes, split boundaries, mixed ordering and frustum
contacts. Both full and sparse views used 100, 1,000 and 10,000
individual draws or 1, 1 and 10 instanced draws. The sparse view
showed 10, 100 and 1,000 objects. Culling submitted just those
objects in one draw per view. Full views retained every object.

A separate instrumented build queried Vulkan pipeline statistics.
The 24 captures matched the primary run. Instancing alone preserved
vertex work. Culling reduced sparse vertex shader invocations from
400 to 40, 4,000 to 400 and 40,000 to 4,000. At 10,000 sparse,
input triangles fell from 20,000 to 2,000. Both paths emitted
2,000 triangles after clipping and invoked the fragment shader
16,000 times. See `design/queries.diff` and
`design/gpu/first/stats.csv`. This measures work on this GPU.

### API, regressions and remaining costs

The three drawing procedures keep native objects private. Stored
procedure variables with inferred and explicit types still work.
The caller can reuse the source slice immediately. Malformed tails,
including invisible instances, rejected the whole call without
damaging earlier draws. Depth ties kept the first color across a
split. An omitted plane contact failed the native count check even
when its pixels were unchanged.

The renderer still projects and validates every input. Conservative
bounds can keep unseen geometry. Host reservation accounts for the
whole slice before filtering, and growth and GPU buffers add to the
1 GiB capture limit. The 1,024-item split is internal policy. Preserve
the order between capture and recording when changing that limit or
the backend. Keep both pixel and trace checks.

Prior Windows consumers, 2D batching, targets, depth, meshes, model
loading, stream reuse, suspension, resize, shader failures and seven
injected recovery paths passed. Clean imports including an external
caller, all 15 workspace tests and the board checker passed. The
report rejected 98 malformed inputs and reproduced the restored
results. Hardware failure was simulated. Results cover one Vulkan
host. DXIL build and interface checks leave native Direct3D 12
verification for M9.

### Recheck the earlier diagnostic totals

The T-033 and T-034 diagnostic scripts included the interval entering
`end_frame`. Both evidence summaries omitted it from the stage list.
Corrected those lists without changing measurements. When checking
a diagnostic subtotal, compare every included interval with the raw
columns before summarizing. For these two runs sum `queue_ticks`,
`end_enter_ticks`, `resources_ticks`, `pipeline_ticks`, `upload_ticks`
and `record_ticks` on each row. Use the median for each round and
subtract the reference in that round before aggregating.

From the root with the archived CSVs, run the local review check.

```powershell
& .\verification\.venv\Scripts\python.exe -B verification/runs/T-035/offline/check_prior_sums.py
```

It matched all four published medians and eight range endpoints
over 4,320 samples. Excluding the entry interval failed to reproduce
all four medians. See `offline/check_prior_sums.log`.
