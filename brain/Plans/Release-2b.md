# Release 2b · Direct3D 12 and performance

Run the [R2 project](Release-2.md) from the same Jai source on both Windows renderers.
Let applications that own the SDL event queue use the same scoped `draw_frame` as other callers.
Keep one frame slot. Static meshes stay in host memory, as in R2. [GPU-local storage](Mesh-storage.md) is separate work.

## Scope and order

**#98, #99, #93 and #94 are complete.** #100 and #80 run when the PC and an agent are free.
R2b and the [2D work of R3 and R4](Release-3-4.md) do not wait for each other.

The R2b candidate is `18672ec` or a later commit without library changes after it. Only a fix that #100 needs may move it.
Such a fix goes on `main` directly after `18672ec`, because `main` takes no other library work before the
[full checks](Release-3-4.md#full-checks-per-ticket). If later library work is already there, use a branch from the candidate.
Later library work is not part of R2b.

[#70](https://github.com/markinspencer/mrknlib/issues/70) accepted Windows x64 Vulkan at
`5f35e98`. The reflection landed at `bd0bca7`.

The [M12 milestone](https://github.com/markinspencer/mrknlib/milestone/22) contains six tasks.
Each task waits for the preceding one to pass. Keep #80 as the sole M12 phase review.

| Order | Task | Required result |
| --- | --- | --- |
| 0 | [#98](https://github.com/markinspencer/mrknlib/issues/98) after #70 | Restorable evidence, working validation layers and reliable untimed checks |
| 1 | [#99](https://github.com/markinspencer/mrknlib/issues/99) | Scoped drawing with host events, one SDL reader and safe frame cleanup on both APIs |
| 2 | [#93](https://github.com/markinspencer/mrknlib/issues/93) | Reviewed parity, lighting and standalone shader packaging on both APIs |
| 3 | [#94](https://github.com/markinspencer/mrknlib/issues/94) | Qualified comparison method, reviewed costs and frozen reference |
| 4 | [#100](https://github.com/markinspencer/mrknlib/issues/100) | One clean Windows candidate with complete evidence and fixes rechecked |
| 5 | [#80](https://github.com/markinspencer/mrknlib/issues/80) | Fresh independent verdict, parity recount and M12 reflection |

Sections A through D amend the [comparison rules](Release-2.md#performance-comparisons) for M12.
#94 must qualify the method before its comparison with #70 counts.
Keep archived verdicts and the separate overlap rules unchanged.

## M12 comparison policy

### A. Which timing results block acceptance?

**Keep the regression check on all 1,274 metrics.** A repeated slowdown on either API blocks acceptance,
even with an unstable control.
Keep every sample, outlier and distribution. Missing data, invalid timing, mismatched work, incorrect
pixels and unsafe resource use always block acceptance.

**Use 342 checks to decide when uncertainty alone blocks acceptance.** Report uncertainty on the other
metrics without claiming gains on them. Freeze both lists before timing a candidate.

| Mode | Checks per API and workload | Total across both APIs |
| --- | --- | ---: |
| Normal presentation | `frame.p95` and `frame.p99` | 132 |
| Serialized | `completed_frame.median`, `cpu.median` and, for six distinct-handle cases, `recording.median` | 144 |
| Throughput | `completed_ms_per_frame` including the final wait | 66 |

Also count long frames. With 100 samples, nearest-rank p99 excludes the worst frame.
For each API and workload, count normal-mode frames longer than 1.5 refresh periods using the recorded rate.
More such frames than baseline in both blocks fails. An excess in just one block is inconclusive.
These CPU intervals cannot establish whether the display missed a refresh.

#### What the archived runs show

Count `report.json` decisions by mode, metric and result after
[replay](../../verification/scenarios/benchmark.md#compare-revisions). Preserve the original verdicts.

| Five-pair report | Inconclusive across all 1,274 | Inconclusive among 342 | Regressions across all 1,274 | Regressions among 342 |
| --- | ---: | ---: | ---: | ---: |
| #72 self-extended | 119 | 6 | 0 | 0 |
| #56 phase-baseline | 111 | 0 | 0 | 0 |
| #63 frame-full-f8a9c89-14 | 107 | 1 | 64 | 18 |
| #63 frame-full-ad11850-21 | 105 | 5 | 0 | 0 |

The 18 regressions cover all six affected Direct3D 12 distinct-handle cases. The subset alone misses other failures.
Adding 3 ms to every normal-mode candidate CPU statistic in #56 triggers 198 regressions and none among the 342.
In the later #63 run all five unresolved checks in the subset had stable controls.
Every paired difference favored the candidate beyond the limit, but the size of the gain varied too much.

#### Sampling and verdicts

Require `--pairs 10 --warmup 15 --samples 100` for the new full profile.
Use ten alternating pairs for calibration and ten in each of two independent comparison blocks.
Reverse the order in the repeat. Freeze the [noise limits](../../verification/scenarios/benchmark.md#compare-revisions)
before timing the candidate. For each metric, use the maximum of 0.05 ms, 5% of the baseline median
and the 80th percentile of absolute paired control differences. Flag that percentile as unstable
if it exceeds both 0.25 ms and 20% of the baseline median.

1. Subtract baseline from candidate. A slowdown repeats when the median and at least eight of ten
   paired differences exceed the limit in each block.
2. For the 342 checks, an unstable control or a block median above the limit is inconclusive unless a regression already blocks.
   Preserve the existing consistency and spread tests for gains. For distinct revisions with stable controls,
   if every pair in both blocks beats the limit but the spread test fails, record no slowdown and withhold the gain.
   Keep other inconclusive results in the subset blocking.
3. For a blocking inconclusive result, diagnose the cause. Allow one confirmation per affected API and mode.
   Repeat calibration and both blocks for all its workloads on the same binaries and host.
   Link both attempts to the original complete two-API run. Keep identical inputs and sampling rules. Reject isolated partial runs and cherry-picked pairs.
   Require an explanation and independent review to clear the original uncertainty.
   A second inconclusive result or conflicting evidence goes to the maintainer. Fix regressions before rerunning.

### B. How much extra startup work is acceptable?

None beyond the limits in A. Keep the original normal-mode `upload_ms` measurement. It times eight small mesh
creations and releases seven before drawing. Apply A's repeated regression rule to it as to any other metric.
Startup budgets and the startup profile belong to [static mesh storage](Mesh-storage.md#startup-costs).

### C. Which revisions need a full comparison?

Run each comparison directly on both APIs. Never add differences across revisions to infer a result.

| Candidate | Full comparisons | Purpose |
| --- | --- | --- |
| #94 reference | #70 `5f35e98` | Detect regressions since R2 |
| #100 clean Windows candidate | #70 again, only if a timing source changed | Confirm the accepted result |

These #94 runs are accepted.

| Run | APIs | Baseline | Candidate |
| --- | --- | --- | --- |
| Common comparison | Both | #70 `5f35e98` | `436ef6e` |
| F1 | Vulkan | #70 `5f35e98` | `9f94bbf` |
| F2 | Direct3D 12 | #93 `f2acce6` | `9f94bbf` |
| F3 | Direct3D 12 | #70 `5f35e98` | `9f94bbf` |

**#100 needs no new full comparison if no timing source changed between `9f94bbf` and the final candidate.**
The timing sources are

- every path in `TIMING_PATHS` in [runner.py](../../verification/compare/runner.py),
- `input.jai`, `audio.jai`, `sdl_events/module.jai` and `wave/module.jai` in `modules/mrknlib`. Every measured
  program contains them, but `TIMING_PATHS` leaves them out. A selector skip alone is therefore not enough.

The [Windows checklist](../../verification/scenarios/windows.md#compare-renderer-performance) has the commands.
The `build.json` files of the accepted runs hold the hashes of the module and driver sources that were built.
They do not list the shader sources, the shader build script or the font. `TIMING_PATHS` covers those.
`9f94bbf` is the starting point for the common comparison too. The comparison tool changed after `436ef6e`,
but not the programs or the launches of that run.

If a timing source changed, repeat the common comparison with #70 and the runs F1, F2 and F3 with the baselines above.
The placement experiment is not one of them.

**Accepted gap.** A slowdown between M10 and #70 stays unknown until the
[storage work](Mesh-storage.md#revisions-to-compare) compares with M10 and M11.

Use the matching driver and shaders for each revision. Run the common unlit suite on both APIs even at #70.
Reuse any other measurement only for identical revisions, binaries, inputs, settings and host when fresh evidence
is optional. Record unsupported historical feature combinations explicitly.

The four archived runs took 73.85 to 74.46 minutes each, from the first `started_ns` to the last
`finished_ns` in `launches.jsonl`. Ten pairs increase the common suite from 920 to 1,820 launches.
Budget roughly 5 foreground hours for the minimum two runs, assuming twice the historical duration per run.
That covers one same-source trial and the #94 comparison with #70.
Measure the trial before scheduling the rest. Extra builds, focused checks, confirmations and reviews add time.

If #94 finds a regression inherited from R2, preserve the historical verdict and keep #94 open.
Trace the change, reopen affected work if its evidence no longer holds and track the remedy.
Obtain approval for any scope change. Recheck the fix and freeze a fresh reference before proceeding.

### D. Where will the comparisons run?

Use the R2 Windows 11 x64 build 26200 host with Core i7-9700K, RTX 2060, driver 32.0.16.1088,
1920 × 1080 at 60 Hz, 100% scale and Balanced power. Match Jacket 0.47.0.
The system debug DLL was absent during planning. Arrange authorized Windows Graphics Tools installation
before the #98 probe. Record the host after setup. The verification task does not install components.

Record compiler flags, display, focus, load, power, presentation, memory types, budgets and CPU-visible
device-local capacity. Serialize desktop work. If the setup changes, requalify the host and rerun the
affected controls and comparisons together. Keep private machine identifiers out of GitHub.

## Acceptance by task

Use [project verification and review](../../AGENTS.md#verify-and-review-before-completion) at every step.
Pin source and binary identities, commands, exit codes, settings, captures, logs and the independent verdict.
Run the relevant automated checks and inspect actual output on every affected backend.
Use [automatic selection](../../verification/scenarios/benchmark.md#compare-revisions) for iteration.
Record each full-run reason in the issue before queueing and pass it with `--full-reason`.
Disable tracing, validation and debug layers for timing. Smoke checks cannot establish performance.

### 0. #98 · Prepare Windows checks

- [ ] Back up the local M10 and M11 evidence, including #54, #56, #63, #66 and #72.
  Include #67, #69, #70 and the equal-tick controls from #73, #77, #81 and #82.
  Preserve the original invalid verdicts, including the #77 and #82 controls called out by #70.
  Check free space for runs and a separate backup destination. Follow archive indexes into worker checkouts.
  Include source archives, builds, drivers, reports, raw samples, captures and incomplete runs. Verify a separate private copy against hashes and replay restored controls.
  Preserve the 479-launch partial #63 repeat as incomplete.
- [ ] Check `d3d12SDKLayers.dll` and run the
  [diagnostic probe](../../verification/scenarios/renderers.md#inspect-diagnostics) with `MRKN_D3D12_DEBUG=1`.
  Require `Direct3D 12 debug layer enabled`, the intended adapter, matched fences and clean shutdown.
  Repeat with the layer active during #99, #93 and final functional checks. Require clean resource-state,
  lifetime and leak diagnostics through shutdown. Missing diagnostics block these steps. Check Vulkan validation too.
- [ ] Reproduce #69's `distinct.tsv` line 143, where validation started and ended on tick `37152534585788`.
  In `verification/compare/evidence.py`, allow equal validation ticks only for new untimed checks.
  Exercise the archived #63 `frame-full-f8a9c89-2` baseline distinct check through `read_launch`.
  Expect `distinct-replacement frame 1: invalid native clock boundaries` under schema 2.
  Whole-run replay stops earlier on a missing host snapshot and cannot prove this rejection.
  Version the rule so schema 1 and 2 replay retains its original verdicts. Check the new version end to end,
  including driver selection, shader inventories, launches, calibration, distinct contrasts and replay.
  On both APIs require all 33 workloads, including the six distinct cases. Reject a missing driver or omitted case.
  Reject reversed clocks, equal timed validation with submitted batches, collapsed recording, wrong IDs,
  altered pixels and out-of-receipt samples. Exercise the distinct replacement on both backends and verify ID 1001.

### 1. #99 · Support scoped drawing with host events

- [ ] Extend [#97](https://github.com/markinspencer/mrknlib/issues/97) in `modules/mrknlib/loop.jai`,
  `platform` and `sdl_events`. Keep `draw_frame(background, body)`, its statuses and diagnostics, and explicit frame control.
  With `open_window`, keep one automatic poll and the 16 ms delay on skips.
  With `open_window_for_host_events`, let the host alone drain SDL, forward events and pace skipped iterations.
- [ ] Start every host window in `.HOST_IDLE`. Allow `begin_poll()` from idle or `.HOST_READY`.
  It clears input edges once and enters `.HOST_POLL`. Only `end_poll()` makes the snapshot ready.
  Before the first completed poll, during a poll or inside an active frame, reject `draw_frame` with
  `.FAILED` and a diagnostic. Leave the queue, frame and input intact. Reopening requires a new poll.
- [ ] Extend the [loop fixture](../../verification/fixtures/loop.jai) and [scenario](../../verification/scenarios/loop.md)
  on both APIs. Replace #97's blanket host rejection with checks for each state.
  Forward two Space taps in one poll. Two successive draws must each see `press_count == 2`.
  Queue another key after `end_poll()`. Neither draw sees it. The host receives it once.
  An empty poll clears the presses. Keep nested poll rejection and the explicit host frame checks.
- [ ] A forwarded close returns `.CLOSED`. A minimized window returns `.SKIPPED`. Neither runs the body.
  Trace skips at frame start and at presentation to verify the host path adds no retry sleep.
  Keep the configured FPS limit on successful presents. Return early inside a 3D view and verify zero submissions.
  The next frame must match the reference on the same window.
- [ ] Turn the [host guide](../../modules/mrknlib/events.md) into a runnable external example.
  Process actions once per completed poll, even if the host draws twice or skips rendering.
  Show how to wait on a skip without spinning. Build outside the checkout, capture a frame, minimize, restore and close
  on both APIs. Update the [frame guide](../../modules/mrknlib/frames.md), module README and
  [Signal Ridge instructions](../../examples/external/ridge/README.md). Retain the ordinary loop and explicit examples.

### 2. #93 · Complete Direct3D 12 support

- [ ] Reconcile the #70 inventory with every [R2 functional and failure check](../../verification/scenarios/release-2.md).
  Run the #66 public workflow and #68 Signal Ridge outside the checkout on both APIs.
  Compare #97 `draw_frame` with explicit control under both event modes. Repeat #99. Check input edges, host SDL forwarding,
  timing, skipped frames, cancellation, errors, resize, restart and cleanup.
- [ ] Implement solid meshes, directional lighting, per-draw filtering and mipmaps in `modules/mrknlib` and the shader package.
  Remove the reduced Direct3D 12 path in `examples/external/scene/main.jai` and obsolete Vulkan-only rejections.
  Replace rejection expectations with positive pixel, depth, sampler isolation, native work and lifetime checks.
  Keep invalid-input coverage, original tolerances and explicit backend selection.
- [ ] Extend the [lighting checks](../../verification/scenarios/lighting.md) on both APIs. Mirror a reverse-wound patch
  in X, then rotate it about Z under a fixed world light. Verify visible and culled faces.
  Use normal `(0.6, 0, 0.8)`, light direction `(0, 1, 1)`, ambient 0.25, intensity 0.75 and base RGB `(200, 80, 80)`.
  Sample inside the patch. Expect `(103, 41, 41)` at +30° and `(167, 67, 67)` at −30° within one channel value.
  After rejecting a bad normal before allocation, upload a valid mesh and present the expected image on the same window.
- [ ] Add a worked shadow example to the [lighting guide](../../modules/mrknlib/lighting.md).
  For a white texture, linear 0.6 encodes to a tint byte of 203. With ambient 0.3 and no diffuse contribution,
  verify the R2 shader produces 61 ±1. Applying the light before sRGB encoding would give 118.
  Preserve R2 pixels on both APIs. Leave linear-light material decisions to R6.
- [ ] Update `tools/build-shaders.ps1`, `verification/compare/metadata.py`, archive detection in `verification/compare/runner.py`,
  fixtures and guides. Validate lighting and filtering modules and manifests for both DXIL and SPIR-V.
  Reject missing or altered artifacts and replay older packages with their original inventories.
- [ ] Keep `tools/build-shaders.ps1 -Backend <backend> -OutputDirectory <directory>` usable on its own.
  Document the shader files and manifests a custom packer must ship for each API.
  From an external project, build each shader package into a caller-selected directory without the project builder.
  Relocate the package and verify a lit, filtered frame with the caller's executable on each API.
- [ ] Have an independent reviewer reproduce the public examples on both APIs. Update [parity](Parity.md)
  and evidence links only for complete matches. Check `BeginDrawing`, `SetTargetFPS`, `GetFrameTime`,
  `GetTime`, `GetFPS`, `GetFontDefault` and all 26 [named colors](Parity/Support.md#named-colors).
  Keep `EndDrawing` Partial. Recount functions separately from colors. Freeze the reviewed #93 source for #94.

### 3. #94 · Qualify the method and freeze the reference

- [ ] In `verification/compare` and the benchmark guide, version the approved policy and retain legacy replay.
  Pin the exact 1,274 metric keys and 342-key subset independently of the runner. Reject added, missing,
  substituted or duplicate keys. Check a paced-only CPU delay, a serialized tail delay and one long frame
  per 100 in every candidate launch. Each must block acceptance.
- [ ] Compare calibration using one binary twice with two independent clean builds of the same baseline.
  Keep build identities and per-build distributions. Test the frozen bands on fresh same-source pairs,
  independently of calibration. For the 342 checks reject unstable controls or a block median outside the band
  in either direction. A repeated difference beyond the limit in either direction on any metric invalidates the control.
  Require both APIs to pass before accepting the method. Verify the injected delay and earlier #63 slowdown still fail,
  and that changed work, malformed evidence and missing samples are rejected.
  Reproduce #63's unresolved cases on the current build and document the outcome.
- [ ] Keep the full runner on both APIs. Add reviewed, replayable paired scripts under `verification` for
  #66 callers, the [#67 matched lit and unlit scenes](../../verification/scenarios/lighting.md#preserve-the-comparison-inputs)
  and [#82 filtering](../../verification/scenarios/filtering.md). Compare each mode with itself across revisions.
  Check the nearest reference. Record nearest, linear and trilinear upload, memory and draw cost separately.
  Match cameras, inputs, timing boundaries, images and native work. Apply A's sampling and verdict rules.
  Record the cost of opting in separately from comparisons of equivalent work.
  For features available only on Vulkan at #70, compare Vulkan directly against #70 with these scripts.
  Use the reviewed #93 port as the first Direct3D 12 reference for those features. Measure the incremental
  cost against unlit and nearest on that API. Require independent review of those costs before freezing #94.
- [ ] Add a sustained lit variant of the [large textured grid](../../verification/scenarios/large-mesh.md)
  to those focused scripts. Keep the common 33 workloads, 1,274 metrics and 342 checks unchanged.
  Reuse the grid's 1,550,841 vertices and 9,289,740 indices. Supply fixed normals and pin the light.
  Upload once and issue one indexed draw per frame. Check the expected lit pixels and trace the upload and draws.
  Record sustained results separately from upload costs. Apply the same focused comparison rules and references
  above. Freeze the lit inputs and results per API.
- [ ] Complete the comparison with #70 in section C. Resolve inherited regressions and blocking uncertainty.
  Then freeze the reference. Pin the accepted #94 source, binaries and evidence separately from #93.

### 4. #100 · Verify the Windows candidate

- [ ] Run the [full Windows checklist](../../verification/scenarios/windows.md), #99 and #93 functional checks
  on both APIs at one clean revision first. Trace copies and retirement during queued release, cancellation,
  failed submission and resize. Then check under section C whether a new comparison with #70 is due.
- [ ] Locate remaining stalls in submission, acquisition, waiting or presentation. Reproduce each suspected
  stall in an independent block. Fix failures through the owning task. Rebuild and repeat affected checks,
  refresh the evidence manifest and obtain fresh review before handing the exact candidate to #80.

### 5. #80 · Review the release independently

- [ ] A fresh read-only reviewer independently builds the external project, exercises #97 and #68 alongside
  explicit frames and runs the scoped host example on both APIs.
  Check that one poll can drive two draws without repeating a gameplay action. Inspect the sustained lit-grid evidence.
  Inspect actual frames, native work, tails, calibration and the comparison reports.
  Recount the [pinned inventory](Parity/Audit.md) and verify evidence behind each promotion.
  R2 handed off 765 functions with zero Verified. Count the palette separately.
- [ ] Record a verdict on the exact candidate, supported combinations, limitations and evidence for or against
  further frame scheduling work. Return failures to verification for fixes and fresh review.
  After a pass, the coordinator records the verdict and [M12 reflection](../../tools/workflow.md#reflect-at-the-end-of-a-phase)
  before closing #80. Then the [approved tag](Roadmap.md#github-milestones-and-versions) can follow.

Keep [static mesh storage](Mesh-storage.md) and [#79](https://github.com/markinspencer/mrknlib/issues/79) outside R2b. Recheck #97, #68 and #99 in #79.
Keep #59 and #60 as its prerequisites. Require a persistent reproduced stall after #80 and separate
[overlap authorization](Release-2.md#conditional-frame-overlap). Leave texture API expansion to R4 and materials to R6.
Game work and any other publication require separate authorization.
