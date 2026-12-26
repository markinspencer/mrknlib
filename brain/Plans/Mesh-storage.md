# Static mesh storage

Keep static meshes in GPU-local memory, so that repeated draws do not read them from host memory again.
Show what that costs at startup and what it saves on repeated draws. Keep one frame slot.

## Scope and order

**This work is outside R2b.** It waits for [#80](https://github.com/markinspencer/mrknlib/issues/80)
and belongs to the [performance work after 3D](Roadmap.md#performance-after-3d), as the maintainer decided on 2026-12-26. Later library releases do not depend on it.
#58 can finish only after [R4](Release-3-4.md), because it also compares with that release.

The [Static mesh storage milestone](https://github.com/markinspencer/mrknlib/milestone/23) contains two tasks and no phase.

| Order | Task | Required result |
| --- | --- | --- |
| 1 | [#57](https://github.com/markinspencer/mrknlib/issues/57) after #80 | Qualified startup and placement checks, approved budgets and bounded staging |
| 2 | [#58](https://github.com/markinspencer/mrknlib/issues/58) | Verified placement, startup cost and sustained gain, compared with M10, M11, #70, R2b and R4 |

## Starting point

- The [startup profile](../../verification/scenarios/startup.md) is not qualified. A launch can miss its fixed
  start time on a quiet PC. That happened about once in 2,500 launches.
- The [placement experiment](../../verification/scenarios/focused.md#run-the-placement-experiment) ended as
  `inconclusive`, because findings on the small grid block. A bandwidth limit is not proven.
- The burst budget is approved. The budgets for single meshes are only proposed.

## Comparison policy

Sections A and D of the [R2b comparison policy](Release-2b.md#m12-comparison-policy) apply here too,
and so do the reuse rules in section C. The rules below come on top.

### Startup costs

| Work | Extra time per API | Status |
| --- | ---: | --- |
| Burst of eight small meshes | 1 ms, about 6% of one 60 Hz frame | Approved |
| One small mesh | 0.5 ms | Proposed |
| One large mesh | 16.7 ms | Proposed |

Do not widen a budget to absorb measurement noise. Three of the eight archived `upload_ms` controls were unstable,
so startup needs its own trials.

- Run separate serialized launches for lit and unlit bursts and each individual size. Start with assets and
  shaders ready. Do not warm up the meshes. Draw all eight burst meshes in distinct visible regions from frame one.
  Verify every native identity, indexed draw, pixel expectation and completion fence outside timing.
- Time from the first creation call to creation return, completion of frame 1 and completion of frame 16.
  Retain each frame time and inspect transfers across all 16 frames. This covers the usual 15-frame warmup.
  Reject unexplained later transfers or recurring static uploads even when faster draws mask their cost.
- Use 20 alternating pairs for calibration and 20 per block for these short launches. For each interval,
  API, size and mesh type, require the absolute median control delta within one quarter of the budget
  and the 80th percentile of absolute control differences below the budget. An unresolved control blocks the decision.
  In each block require the median and at least 16 of 20 paired increases within budget.
  Two failed blocks reject the change. Use section A's confirmation rule for a single failed block.
- Allow a repeated increase of the normal-mode `upload_ms` only when traces attribute it to the storage change,
  both paced block medians of paired increases stay within the burst budget and all serialized checks pass.
  This is the only exception to section A. Keep the original slowdown visible. Report startup, peak temporary
  and resident bytes, native transfers and how many draws recover the cost, if measurable.

### Revisions to compare

The reference is the one frozen by [#94](https://github.com/markinspencer/mrknlib/issues/94).
Freeze a fresh one if the renderer changed since.

| Candidate | Full comparisons | Purpose |
| --- | --- | --- |
| #57 | The reference, if the default path changes or equivalence is uncertain | Isolate staging. Always measure forced staging separately. |
| #58 | The reference. Include #57 if its default path changed or equivalence is uncertain. | Isolate placement and the combined storage change |
| Finished #58 | M10 `c93256c`, M11 `ef22599`, #70 `5f35e98`, the R2b release and the R4 release | Check the cumulative cost once |

R2b does not compare with M10 or M11, and R4 ends without a long timing comparison. A slowdown from before #70 or
after R2b therefore appears only here, and a storage gain can partly hide it.
If the finished work is slower than M10 or M11, compare the pinned #94 build with that revision before
assigning a cause. Compare any later runtime change with the accepted GPU-local build too.

Document the source, build and trace evidence for any unchanged default. A selector skip alone cannot establish that.
Compare both APIs with the reference in the [focused workloads](../../verification/scenarios/focused.md) too.
Never count an unproven gain toward #58.

## Acceptance by task

Follow the [evidence rules of R2b](Release-2b.md#acceptance-by-task). Run the functional checks of both tasks with the
Direct3D 12 debug layer and Vulkan validation active. Require clean resource-state, lifetime and leak diagnostics
through shutdown. Missing diagnostics block these steps.

### 1. #57 · Stage immutable mesh uploads

Finish the first four checks before any storage change.

- [ ] Qualify the startup profile. Fix the settle step first. Then repeat the frame 2 delay control on both APIs
  and the complete startup run with two clean builds. The injected delay must exceed the cumulative budget through
  frame 16 in both blocks. Require rejection even with a fast first frame. Verify missing meshes and hidden
  upload work are detected. Verify the burst budget per API.
- [ ] Obtain maintainer approval for the budgets of single small and large meshes.
- [ ] Prove or refute a bandwidth limit with actual heap placement and transfer counters or the placement experiment.
  Find the cause of the noise on the small grid, then repeat the whole experiment once.
  Payload divided by CPU completion time cannot identify bus traffic. If no limit is demonstrated,
  resolve the host choice first. Have a fresh reviewer reproduce the large-mesh comparison
  on both APIs and inspect tails and placement.
- [ ] Freeze a fresh reference if the renderer changed since #94.
- [ ] In both backend modules, stage vertex and index data for `Mesh` and `Lit_Mesh`.
  Normalize normals in CPU staging memory before copying. Avoid reads from mapped video memory.
  Force staging even on mappable devices through a recorded build option. Pin it per side in the plan,
  build records and every launch receipt. Clear inherited `MRKN_*` overrides for timings. Reject a forced build
  substituted for a default during replay. On Vulkan, trace the copy into a device-local buffer and verify
  visibility to vertex and index reads. On Direct3D 12, trace the upload to DEFAULT and the transition out of `COPY_DEST`.
- [ ] Extend mesh, lighting and transfer fixtures. Overwrite caller arrays on return. Check the first draw,
  asymmetric pixels, index order and lighting. Cross capacity boundaries, interleave textures and test large meshes.
  Force allocation and copy failures. Reject partial handles. Wait for copy completion before reusing staging space.
  Protect pending work through release before first use, shutdown and restart.
  Measure the [startup costs](#startup-costs) and reconcile upload counts against traces.

### 2. #58 · Select GPU-local storage by default

- [ ] Use Vulkan device-local and Direct3D 12 DEFAULT storage for both mesh types. Record actual flags,
  heap types and bound ranges. Exercise forced staging and any direct path. Normalize lit normals on the CPU
  before any direct write. Keep transient data separate. Check memory pressure, fallback or useful failure,
  stale handles and replacement. Trace placement, copies and retirement during queued release, cancellation,
  failed submission and resize. Verify identical output and no recurring static upload.
- [ ] Run the checks of the [comparison policy](#comparison-policy) on both APIs. Require an `improvement` against
  the reference on the original unlit large grid's serialized `completed_frame.median` in both blocks
  on each API with a demonstrated bandwidth limit.
  Require at least one such API. The other must pass every applicable regression and startup check.
  Report each API separately. Check small meshes, startup, memory and paced tails.
- [ ] Have a fresh reviewer reproduce the large-mesh comparison on both APIs with the finished storage change
  and inspect tails and placement.
- [ ] Recheck the focused lit and filtered workloads. Compare the sustained lit grid directly with the reference
  on each API under section A's rules. Hold geometry, lighting, texture, camera and draw count fixed across revisions.
  Verify matching images and no recurring static transfers. Report lit results separately from the unlit gain.
