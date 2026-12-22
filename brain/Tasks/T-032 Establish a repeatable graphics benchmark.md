---
status: Complete
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-031]
owner:
question:
reviewer:
---

## Outcome

A developer can reproduce baseline submission and frame costs without a game simulation.

## Scope

Create fixed geometry, camera paths and seeds for 100, 1,000 and 10,000 objects. Include fully visible and partially visible views. Keep a reference submission path.

## Acceptance checks

- [x] Record host, driver, backend, resolution, presentation mode, warm-up, sample count, visible counts, draw counts and median and p95 frame times.
- [x] Repeat a run to estimate variance. Save reference images and distinguish measured CPU submission time from GPU duration or unavailable GPU timing.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified the full and sparse reference at all three sizes.

## Progress and verification

### Reference protocol

- benchmark_scene `35b97d1`, benchmark_driver `e546ca9` and
  benchmark_report `e29db97` combined over `0c0a876`. Follow the
  [benchmark guide](../../verification/scenarios/benchmark.md).
  Raw files and commands are under `verification/runs/T-032/`.
- Windows 11 Pro x64 build 26200, Core i7-9700K, RTX 2060 driver
  32.0.16.1088, Vulkan, 800 by 600 client at 96 DPI, 60 Hz FIFO.
  Jacket 0.47.0 with `-o` (LLVM O2). Camera at X 0 then 720,
  looking down negative Z at depth 300, vertical FOV 90 degrees.
  Seed 173 sets the opaque colors and quarter turns. The full and
  sparse views show 100% and 10% of each grid.
- In each round each case warmed up for 15 frames before 90 timed
  frames. Three rounds ran forward, backward, forward per process.
  A 10 MHz counter measured CPU scene submission from `begin_3d`
  through `end_3d`. Frame time includes `begin_frame` through
  `end_frame`, backend recording, waits and presentation. GPU
  duration and scanout time were unavailable. No tracing, capture,
  console output or validation layers during timing.

### Clean integrated runs

The two review processes kept all 3,240 samples. Entries below
are the minimum and maximum of six round statistics, in milliseconds.
Each median averages ranks 45 and 46. Each p95 uses rank 86.
Calls count successful mesh submissions. Draws are native commands.
The visible count follows from projected coverage.

| Objects | View | Visible | Calls | Draws | Frame median | Frame p95 | CPU median | CPU p95 |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 100 | Full | 100 | 100 | 100 | 16.55155–16.69575 | 16.98460–17.81930 | 0.00530–0.02110 | 0.00560–0.02930 |
| 100 | Sparse | 10 | 100 | 100 | 16.54760–16.70710 | 17.53410–18.89630 | 0.00530–0.02155 | 0.00580–0.03000 |
| 1,000 | Full | 1,000 | 1,000 | 1,000 | 16.60995–16.85920 | 17.52440–17.96760 | 0.03990–0.11700 | 0.09650–0.18490 |
| 1,000 | Sparse | 100 | 1,000 | 1,000 | 16.52285–16.71360 | 17.50490–17.99350 | 0.03985–0.13940 | 0.09800–0.25370 |
| 10,000 | Full | 10,000 | 10,000 | 10,000 | 16.39995–16.59640 | 17.45930–17.91880 | 0.38475–0.49525 | 0.39410–1.20350 |
| 10,000 | Sparse | 1,000 | 10,000 | 10,000 | 16.30415–16.72290 | 17.58420–17.99210 | 0.38575–0.51105 | 0.39630–0.74760 |

### Independent review and repeat variation

review_benchmark_gpu and review_benchmark_data passed
`19c3a3d779a336afbabd9e5a69c6b96ceb33ac32`. See
`native/verdict.txt`, `offline/verdict.txt`, `native/proof/check/`,
`native/proof/time1/`, `native/proof/time2/` and `offline/ranges.md`.

- Independent projection matched all 2,880,000 reference pixels.
  The first CPU reference inverted a quarter turn. The top-left
  sample at (20,10) showed the error before timing. The corrected
  reference and camera crop matched actual Vulkan output. Wrong
  tint, duplicate and dropped objects, a one-pixel translation
  and a shifted camera each failed. Restored captures matched.
- Tracing 100 fully visible objects showed 100 indexed draws with
  six indices and one instance each, one upload submission, one
  frame submission and one present. The layer guard rejected timing
  under explicit validation. Truncated and inconsistent CSVs failed.
  The external consumer, prior mesh, task checker and 15 tests passed.
- In the six review rounds the 10,000-object full view had a
  0.11050 ms CPU median spread and a 0.80940 ms CPU p95 spread.
  Four earlier worker processes added 6,480 samples. Their CPU
  medians for that case spanned 0.38450 to 0.95265 ms. The worker
  binaries had matching code sections. Changing build path and
  line endings reproduced differences between worker and review
  builds. Keep the earlier ranges separate.
- The same executable varied within and between runs. Two separate
  diagnostic runs observed load and clock changes on Balanced power.
  They do not establish the cause of the earlier variation and are
  excluded from the table. No samples were trimmed. Compare paths
  in alternating order in the same build. FIFO pacing can mask
  submission cost. No speed claim.
