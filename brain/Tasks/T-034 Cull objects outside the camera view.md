---
status: Complete
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-033]
owner:
question:
reviewer:
---

## Outcome

The renderer can skip geometry known to be invisible without losing visible content.

## Scope

Use conservative bounds and a deterministic reference switch. Keep spatial simulation out of the library.

## Acceptance checks

- [x] Compare culling on and off for a fixed camera path, including near-plane intersections and objects touching each frustum edge. Preserve visible pixels.
- [x] Record fewer submitted instances for the sparse view and quantify overhead in the fully visible view using the M7 benchmark.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified on Windows Vulkan at 92291e0. Visibility checks are opt-in.

## Progress and verification

### API and bounds

Run the [frustum checks](../../verification/scenarios/frustum.md)
and [visibility benchmark](../../verification/scenarios/benchmark.md).
Local evidence under `verification/runs/T-034/` includes the worker
records in `api/`, `scene/` and `bench/` and the independent reviews
in `native/` and `offline/`.

- Use `draw_mesh_instances_in_view` to opt in and
  `draw_mesh_instances` as the unculled reference. A default
  fourth parameter broke an existing typed procedure variable.
  Overloading the name broke an inferred one. Both forms and the
  guide examples passed with distinct names. See `api/compat.log`
  and the [Jacket checks](../Jai%20toolchain.md#check-callers-that-store-a-procedure).
- Project the origin-centered mesh bounds using the same clip columns
  as the vertex shader. Expand each interval by a relative 0.000002
  of the absolute row bound plus 1e-36. Reject only when the interval
  lies wholly beyond a plane. Independent intervals can keep invisible
  meshes, especially when depth and W vary together. The worker
  checked 65,000 matrices in each build against eight corners under
  three arithmetic models. No rejected box violated the check.
  Removing the margin caused 4,095 failed comparisons. See
  `api/numeric.log`.
- Validate every input, including hidden tails, and compact survivors
  in order. The full input must fit the remaining capture limit.
  Only retained copies consume that space for later calls. A reduced
  capacity test checked both cases. A fully rejected call leaves
  earlier draws and depth intact. A cleared frame without mesh
  shaders needed no draw. Both optimized and default builds passed
  the capture, release, invalid input and recovery probes.

### Moving camera

Each frame starts with 2,071 instances. The camera shifts left and
right and rolls 90 degrees. The first rolled reference reflected
the image and failed at (88,0). The corrected mapping agreed with
the unculled baseline before comparing paths. All 524,288 pixels
matched. The centered and rolled views kept 1,040 instances and
the translated views kept 1,039 each.

Traces confirmed all six contacts in the center, including contacts
that cover no pixels. One panel crossed the eye and near plane.
Another left one visible row at the far plane. Compaction retained
the earlier color at an equal-depth overlap across a 1,024-item
split. A missing sliver, reversed tie and disabled culling all
failed. Removing a far contact preserved the image and failed the
trace check.

### Paired costs

Jacket 0.47.0 `-o` on Windows 11 x64 build 26200, i7-9700K and
RTX 2060 with driver 32.0.16.1088. Vulkan BGRA8 UNORM, 800×600,
60 Hz FIFO, seed 173 and 10 MHz performance counter. Both paths
used the same executable. Two processes started in opposite orders
and reversed both orders for round two. Each arm ran 15 warm-up
frames then 90 measured frames per case per round.

Each path accepted the whole array in one call. Traces show the
number submitted to Vulkan. Times are median paired changes in ms
over six rounds, culling on minus off. CPU measures queueing from
`begin_3d` through `end_3d`. Frame time includes recording, waiting
and presenting. All 6,480 samples are in `native/proof/`. For absolute
values, matched ranges and p95s see `offline/integrated-table.md`.

| Objects | View | Submitted | Draws | CPU median | CPU p95 | Frame median | Frame p95 |
| ---: | --- | --- | --- | ---: | ---: | ---: | ---: |
| 100 | Full | 100 → 100 | 1 → 1 | +0.00070 | +0.00080 | −0.02030 | −0.02665 |
| 100 | Sparse | 100 → 10 | 1 → 1 | +0.00070 | +0.00060 | −0.00273 | +0.01700 |
| 1,000 | Full | 1,000 → 1,000 | 1 → 1 | +0.00710 | +0.00645 | +0.02603 | +0.00510 |
| 1,000 | Sparse | 1,000 → 100 | 1 → 1 | +0.00630 | +0.00630 | −0.01600 | +0.00990 |
| 10,000 | Full | 10,000 → 10,000 | 10 → 10 | +0.07075 | +0.18345 | +0.01305 | −0.00345 |
| 10,000 | Sparse | 10,000 → 1,000 | 10 → 1 | +0.05898 | +0.04075 | −0.06563 | +0.05485 |

All 36 paired CPU medians rose. At 10,000 full, the increases
ranged from 0.06930 to 0.08485 ms for medians and 0.07700 to
0.30490 ms for p95. Frame median changes went both ways in each
case. GPU duration and memory traffic were unavailable.

Separate measurements in `native/diagnostic/stats.log` at 10,000
sparse showed the upload interval fell 0.05575 ms as addressed
instance data fell from 800,000 to 80,000 bytes. The CPU sum of
queueing, entry into `end_frame`, resource checks,
pipeline preparation, upload and recording
changed by +0.00280 ms sparse (−0.05495 to +0.01025) and +0.07338 ms
full (+0.05665 to +0.12965). This excludes frame preparation,
acquisition, queue submission and presentation. Use culling to reduce
offscreen work when it matters. Keep the simpler unculled path for
fully visible sets. No general frame-rate gain was established.

### Worker cross-check

The separate worker build recorded median paired CPU changes of
+0.575 ms full and +0.317 ms sparse at 10,000 objects. In a second
executable, both paths ran in each frame in alternating order.
Median paired differences were +0.0796 ms full and +0.0653 ms
sparse. Going first raised the cost. The old and new unculled
procedures also traded places when run in opposite orders.
Keep those separate checks out of the main table. See
`bench/visibility-table.md`, `bench/diagnostic/stats.log`
and `api/comparison.log`.

### Independent review

The worker branches ended at `63150e9` for the API, `91e77c0`
for the moving camera and `c5547d3` for the benchmark.
review_cull_gpu and review_cull_math passed the combined revision
`92291e055e05ce08d688c82c309d9b1240c37e34`. See
`native/verdict.txt` and `offline/verdict.txt`.

- The independent checks matched all 11,520,000 benchmark and split
  pixels plus 98,304 mixed pixels and all four camera poses in both
  modes. An additional sheared scene with a shifted camera matched
  786,432 pixels in default and optimized builds. Numerical checks
  covered 11,453 cases, including extreme bounds and cancellation.
- A separate copy reported actual upload sizes after the copy in
  `native/upload.log`. At 10,000 sparse the transfer fell from
  800,000 to 80,000 bytes with the same rendered output.
- Earlier examples and fixtures, inactive-window input replay,
  seven injected faults and recovery, consumers, both earlier report
  formats, the task checker and 15 tests passed. All 77 Vulkan
  validation sessions ran without reported hazards. No physical
  device loss or memory exhaustion was induced.
