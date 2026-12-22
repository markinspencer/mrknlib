---
status: Complete
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-032]
owner:
question:
reviewer:
---

## Outcome

Repeated compatible meshes can share native draws while preserving per-instance transforms and color.

## Scope

Add an internal instanced path or simple bulk call justified by the benchmark. Preserve ordering constraints and handle capacity splits.

## Acceptance checks

- [x] Compare images, object counts and transform colors with the reference across all three sizes. Force a split at a batch boundary.
- [x] Show fewer native draws for the 1,000-object compatible case. Repeat matched timing runs and explain any measured regressions.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified on Windows Vulkan at a86c939. Keep mesh instancing opt-in.

## Progress and verification

### Repeated draws

The API, Vulkan and benchmark branches ended at `5ad99c8`, `c4e0f9b`
and `04677a2`. The combined revision is
`a86c939978b1d8a2ee7511b0a6d8da15a8fe818b`.
Run the [mixed fixture](../../verification/scenarios/instances.md),
[shader checks](../../verification/scenarios/shaders.md) and
[paired benchmark](../../verification/scenarios/benchmark.md).
Local commands, traces, captures and raw samples are under
`verification/runs/T-033/`. The three worker records are in
`api/`, `vk/` and `bench/`.

- One `draw_mesh_instances` call captures a slice of transforms and
  tints for one mesh and texture. The original scalar API remains
  available. The two paths share projection and validation. A bad
  tail leaves earlier commands intact and queues none of its prefix.
  A reduced capture limit exercised rejection and reuse of remaining
  capacity without exhausting the full 1 GiB per-frame allowance.
- Binding 3 reads 80 bytes per instance after streamed 2D and triangle
  vertices. Each group advances by at most 81,920 bytes. A 10,000-item
  group used nine draws of 1,024 and a final 784. The mixed frame
  exercised both sides of a split, depth ties, a new view, a render
  target, scratch reuse and release before submission. Reversing an
  equal-depth pair or leaking a rejected prefix changed the expected
  pixels. The stream test covered buffer growth, resize, suspension,
  restore and reuse. Simulated allocation and submission failures and
  a truncated shader all recovered on the same window.

### Integrated timings

Windows 11 x64 build 26200, i7-9700K, GeForce RTX 2060 driver
32.0.16.1088, Vulkan BGRA8 UNORM, 800×600, 60 Hz FIFO, Balanced
power. Jacket 0.47.0 `-o`, seed 173 and a 10 MHz performance
counter. Two processes used the same executable, starting with
opposite paths and reversing both orders in their second round.
Each case had 15 warm-ups and 90 measured frames per path per
round. All 6,480 measured frames are in `native/proof/`.

Each entry gives the median of six round medians and the median of
six round p95s, in ms. CPU covers `begin_3d` through `end_3d`.
Frame time also includes recording, waits and presentation.
GPU duration was unavailable. Both paths accepted every object.
The sparse view showed a tenth of the objects.

| Objects | View | Scalar frame | Bulk frame | Scalar CPU | Bulk CPU |
| ---: | --- | ---: | ---: | ---: | ---: |
| 100 | Full | 16.634 / 17.771 | 16.675 / 18.020 | 0.021 / 0.034 | 0.017 / 0.024 |
| 100 | Sparse | 16.628 / 17.878 | 16.549 / 18.711 | 0.018 / 0.030 | 0.020 / 0.024 |
| 1,000 | Full | 16.617 / 17.851 | 16.661 / 17.852 | 0.194 / 0.303 | 0.109 / 0.160 |
| 1,000 | Sparse | 16.642 / 17.883 | 16.656 / 17.870 | 0.192 / 0.269 | 0.090 / 0.198 |
| 10,000 | Full | 16.631 / 17.658 | 16.588 / 17.903 | 0.557 / 0.700 | 1.152 / 1.863 |
| 10,000 | Sparse | 16.587 / 17.794 | 16.675 / 17.842 | 0.515 / 0.733 | 1.015 / 1.684 |

For paired differences see `offline/integrated-table.md` and
`offline/statistics.log`. At 1,000 the median of within-round
CPU median changes was −0.069 ms full and −0.104 ms sparse.
Both CPU measures improved in five of six full pairs and every
sparse pair. At 10,000 both CPU measures regressed in all 12 pairs.
The full median change was +0.550 ms (+0.224 to +0.855) and sparse
+0.525 ms (+0.309 to +0.936). Frame results varied. At 100 objects
the full frame median rose in six pairs and the sparse frame p95
rose in five. Median paired increases were 0.048 and 0.812 ms.

### Repeat variation

The separate worker executable recorded 6,480 paired samples in
`bench/proof/`. At 1,000 objects CPU p95 fell in all 12 pairs.
At 10,000 objects submission medians rose in four of six rounds per
view. The median paired increases were 0.136 ms full and 0.146 ms
sparse. The full-view instanced medians ranged from 0.380 to 1.356 ms.

A separate diagnostic queued both 10,000-object paths in the same
frame, alternating which came first. Instancing took less CPU time
in all 540 comparisons. The median differences were −0.139 ms with
scalar first and −0.125 ms with instancing first. In adjacent isolated
runs, the instanced arm took longer and whole-host processor performance
counters were lower. This is consistent with load changing processor
speed under Balanced power and FIFO pacing. Those counters cannot
identify the executing core's speed. The two paths also shared caches
and added work in the diagnostic. Keep those results separate from
the benchmark. See `bench/diagnostic/stats.log`.

The old executable's 1,000-object full CPU median was 0.040 ms
during T-032. Rerunning that same binary gave 0.176 ms, alongside
0.170 ms for the new reference-only run. At 10,000 these were 0.596
and 0.607 ms. The corresponding sparse runs rose from 0.114 to
0.157 ms and 0.487 to 0.568 ms. The latter three-round ranges
did not overlap. These separate launches were sequential. Compare
alternatives in the same build and session.

The independent reviewer added measurement points to a disposable
build at 10,000. See `native/instrument.py` and
`native/diagnostic/stats.log`. Recording from image acquisition
through command buffer completion fell in every pair. The two
medians went from 1.644 to 0.091 ms full and 1.253 to 0.065 ms
sparse. The instance upload added 0.142 and 0.105 ms in paired
medians. Summing CPU queueing, entry into `end_frame`, resource checks,
pipeline preparation, upload and recording gave paired median changes of
−1.064 ms full (−1.629 to +0.519) and −0.592 ms sparse (−0.711
to −0.183). The summed p95 fell in every pair. These sums exclude
frame preparation, acquisition, queue submission and presentation.

Keep instancing opt-in. The measured recording savings and lower
1,000-object submission times justify it. Callers with small sets
or latency-sensitive submission can keep the scalar path. The
results do not establish a frame-rate gain or a universal cutoff.

### Independent review

review_instance_gpu and review_instance_data passed the combined
revision above. See `native/verdict.txt` and `offline/verdict.txt`.

- All 7,200,000 benchmark pixels matched, including 2,880,000 per
  path against T-032. Each step from 1,023 to 1,024 to 1,025 changed
  exactly 16 pixels. Traces confirmed 100, 1,000 and 10,000 scalar
  draws became 1, 1 and 10 in the corresponding bulk calls. The
  1,025-item case recorded 1,024 then one. A dropped tail, one-pixel
  shift and wrong tint each failed.
- All 98,304 mixed pixels matched. After a camera roll and resize,
  both paths matched outside the intentional frame marker. An
  independent calculation checked 328,438 samples. Exact comparison
  between paths covered the remaining 138 edge samples. Six streamed
  frames retired all 33 explicit allocations and ten pipelines.
  Interrupted frame guards and earlier rendering checks passed.
  All 82 validation sessions were free of reported hazards.
- Eleven SPIR-V modules and five DXIL signatures passed. DXIL covers
  compilation and interfaces only. Failures were simulated. Actual
  host memory exhaustion remains subject to the allocator's behavior.
  Consumer checks, 25 invalid CSVs, task validation and 15 workspace
  tests passed.
