---
status: Complete
priority: Normal
milestone: M10 Baselines
depends_on: [T-054]
owner:
question:
reviewer:
---

## Outcome

Expose the cost of drawing the same large indexed mesh for many frames. Keep the small-object reference so a fix for one workload cannot hide a regression in the other.

## Scope

Extend the graphics benchmark with deterministic generated geometry with about three million submitted triangles, a smaller control and an asymmetric textured reference. Reuse the same mesh across frames. Keep private assets and game code out of the fixture.

## Acceptance checks

- [x] Build the same external caller on both Windows backends. Record input hashes, resolution, fixed camera, index counts, bounds and material. Overwrite the source arrays immediately after upload. Verify known pixels, depth and winding on the first and a later frame.
- [x] Confirm native index and instance counts in an untimed trace. Remove a visible section in a disposable copy. The image check must reject it even if the draw count stays the same.
- [x] Save an optimized pre-change run with setup time, uploaded bytes and steady frame intervals separated. Reproduce the workload on a clean checkout without the game. Retain the original full and sparse cases and the instance split checks.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Mesh checks](../../verification/scenarios/mesh.md)

The six-index quad in `verification/fixtures/benchmark_scene.jai` isolates submission cost. It exercises little vertex bandwidth.

## Human input

## Progress and verification

The [external caller](../../verification/scenarios/large-mesh.md) reuses
one grid at 1280 by 720. The small and large inputs submit 48,388 and
3,096,580 triangles. Source hashes, bounds, camera, material and cleared
array hashes matched across Windows Vulkan and Direct3D 12.

- Both renderers matched all 921,600 pixels on frames 1 and 9 at each size.
  The near yellow square remained visible and the reversed square stayed
  hidden. Native traces showed one instance and 145,164 or 9,289,740
  indices per frame. Repeating rows instead of drawing the lower band
  preserved those counts. Both image checks failed at (64, 596).
- The large upload wrote 68,175,780 mesh bytes once and 24 texture
  bytes. Vulkan used host-visible coherent memory on heap 1. Direct3D 12
  used an upload heap. Both APIs passed all 24 original quad captures
  including full and sparse views and the 1,023 to 1,025 instance boundary.
- Five optimized launches per API and size used 30 warmups and 120
  samples each. Across the five launches median small and large mesh
  setup took 0.427 and 13.186 ms on Vulkan and 0.421 and 16.729 ms on
  Direct3D 12. The four case medians ranged from 16.645 to 16.660 ms on the
  60 Hz desktop. All 2,400 samples ran in the background. These results
  establish a pre-change reference only. T-056 measures foreground,
  serialized and sustained performance separately.

The `mesh_data_review` audit found two issues in the initial summary at
`0e7197017344286e418ed9be27b473b9f4ca0a9c`. It accepted a copied
launch and counters beyond native limits. `large_mesh` reproduced both
and fixed them in `ba881006a15c1a51896458afc4c364fb0001c2fa`.
The report now rejects identical complete logs even with different line
endings. Equal medians from distinct logs remain valid. Setup and timer
values must fit signed 64-bit counters. Working sets must fit unsigned
64-bit fields. Distinct logs alone cannot prove separate launches.

The combined revision is `8717de05f78636aa857593693ca00ca245a9f087`
over `835bfd449f6684b0962151f1ef03adf29abc169e`.
Independent PASS from `grid_report_review`. All 160 summary values
matched. The corrected command rejected 31 invalid datasets and accepted
five valid edge cases. The clean export passed 15 Python tests and the
checker for 73 notes.

Independent PASS from `grid_live_review`. Both clean external builds
reproduced the images and native work. Reversing depth, changing winding
or dropping instance tails failed the checks. All 67 compared inputs matched.
Executable bytes varied with the build path. The evidence keeps separate
binary hashes for the original measurements and later builds. Vulkan
validation passed. The Direct3D 12 debug layer was unavailable (0x887A002D).
Shutdown fences matched and device references reached zero.

Rerun commands and local results live in
`verification/runs/T-055/<role>/verdict.txt`. The worker worktree holds
`large_mesh` and `large_mesh/validation`. The main checkout holds the
three review records. Use `large_mesh/nonactivating` for the 20 measured
launches. Keep the six unsuccessful foreground trials separate.
