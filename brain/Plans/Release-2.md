# Release 2 backlog

Build a standalone Jai project with a timed sprite, a label and a 3D view. Move the package, fix a missing asset and recover from an invalid draw. Verify the public project on Windows x64 with Vulkan. Keep existing Direct3D 12 support. [R2b](Release-2b.md) completes new Direct3D 12 work and performance verification.

[Roadmap](Roadmap.md) · [Parity tracker](Parity.md) · [API review](API-review.md) · [Task board](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) · [Release 1 record](Backlog.md)

For package paths, timing, images and fonts, start with the [Jai reuse audit](Parity/Jai.md#first-decisions). Keep any temporary compiler dependencies private under the [product specification](Specification.md#official-jai-and-the-temporary-compiler).

## Scope and order

The [R2 milestone](https://github.com/markinspencer/mrknlib/milestone/12) covers **24 tickets**. Follow M10 → M11 → M13. The [R2b milestone](https://github.com/markinspencer/mrknlib/milestone/22) retains the M12 label and follows #70. Planning records #52, #71 and #96, [static mesh storage](Mesh-storage.md) and conditional frame overlap stay outside both releases.

Use the [R2 checklist](../../verification/scenarios/release-2.md) for all remaining R2 tasks. Keep the evidence from completed work, including #53, #55 and both renderers. For #63 and #76, preserve queued commits, review findings and prior captures. Resolve functional failures and verify the integrated candidate. Record incomplete or inconclusive comparisons explicitly and transfer timing follow-up to #94. No full comparison or repeat is due for R2.

Follow [project coordination](../../AGENTS.md) and GitHub prerequisites. After #63, run #64 and #73 in parallel where ownership permits. #77 follows #64. #66 reviews the full developer workflow before #81. #97 follows #66 and can proceed alongside #81, #67 and #82 when file ownership permits. #68 requires #97, #67 and #82. Serialize shared files and desktop captures.

Each phase ends with a fresh review of the combined result. A missing or failed review blocks the next phase. Fix the cause and repeat affected checks. No game work, publication or change to the remote is part of this plan.

### M10 Baselines

Use the existing external caller and reusable grid as references. Compare clean revisions under matching conditions. Separate the cost of many distinct handles from the cost of many instances of one object.

- [#55 Design the first drawing experience](https://github.com/markinspencer/mrknlib/issues/55)
- [#53 Benchmark a large reusable mesh](https://github.com/markinspencer/mrknlib/issues/53)
- [#54 Compare benchmark performance across revisions](https://github.com/markinspencer/mrknlib/issues/54)
- [#72 Measure scenes with many distinct meshes](https://github.com/markinspencer/mrknlib/issues/72)
- [#56 Review the performance and API baselines](https://github.com/markinspencer/mrknlib/issues/56) **Independent review**

### M11 Developer experience

Preserve one public import during #78. Then work on the package, renderer data, frame lifetime and events. Asset tasks build on the package. Timing and sprite diagnostics follow frame recovery. Include the mixed 3D scene in this review, before storage changes.

- [#78 Separate the public module from renderer internals](https://github.com/markinspencer/mrknlib/issues/78)
- [#61 Build and locate shaders outside the checkout](https://github.com/markinspencer/mrknlib/issues/61)
- [#62 Query the active renderer as data](https://github.com/markinspencer/mrknlib/issues/62)
- [#63 Recover from an unfinished frame](https://github.com/markinspencer/mrknlib/issues/63)
- [#64 Return sprite diagnostics with the draw result](https://github.com/markinspencer/mrknlib/issues/64)
- [#65 Share one SDL event stream with the host](https://github.com/markinspencer/mrknlib/issues/65)
- [#73 Expose frame timing and a frame rate limit](https://github.com/markinspencer/mrknlib/issues/73)
- [#74 Load PNG and JPEG textures](https://github.com/markinspencer/mrknlib/issues/74)
- [#75 Draw with named colors and a default font](https://github.com/markinspencer/mrknlib/issues/75)
- [#76 Load and measure TrueType fonts](https://github.com/markinspencer/mrknlib/issues/76)
- [#77 Diagnose drawing in the wrong scope](https://github.com/markinspencer/mrknlib/issues/77)
- [#66 Review the external developer workflow](https://github.com/markinspencer/mrknlib/issues/66) **Independent review**

The [M12 Direct3D 12 and comparison work](Release-2b.md#scope-and-order) follows the Vulkan release. [Static mesh storage](Mesh-storage.md) comes after M12. #81 requires #66 and can proceed with the existing storage path.

### M13 Mesh drawing and release verification

On Vulkan, remove the placeholder texture first. Lighting and filtering can then proceed independently where files permit. After #66, simplify the caller-owned loop on the same renderer. Extend the M11 project with lighting, filtering and the simple loop, replay the complete checks for both loop paths and obtain the final verdict.

- [#81 Draw solid meshes without a placeholder texture](https://github.com/markinspencer/mrknlib/issues/81)
- [#67 Light meshes from vertex normals](https://github.com/markinspencer/mrknlib/issues/67)
- [#82 Choose texture filtering per mesh draw](https://github.com/markinspencer/mrknlib/issues/82)
- [#97 Simplify the game loop while keeping explicit frame control](https://github.com/markinspencer/mrknlib/issues/97)
- [#68 Show a complete external 3D caller](https://github.com/markinspencer/mrknlib/issues/68)
- [#69 Verify the Vulkan release candidate on Windows](https://github.com/markinspencer/mrknlib/issues/69)
- [#70 Review Release 2 on Windows Vulkan](https://github.com/markinspencer/mrknlib/issues/70) **Independent review**

## What counts toward parity

| R2 work | Proof required for R2 | Later work |
| --- | --- | --- |
| #97 | A short caller-owned loop with automatic polling and current frame timing, safe cleanup on early exit, skipped presentation distinct from failure, and visible diagnostics. Keep explicit frame control, polling and host SDL forwarding on the same renderer. | R3 finishes input and camera controls. R4 adds clearing within a pass. |
| #63 and #73 | [Core](Parity/Core.md) frame begin and end, explicit polling, skipped frames and presentation errors, elapsed time, delta time, FPS and a removable cap | R3 finishes input and camera controls. R4 adds clearing within a pass. |
| #74 | PNG and JPEG files through the public texture loader, with existing BMP and RGBA behavior preserved | R4 finishes [image and texture operations](Parity/Textures.md). |
| #75 and #76 | [Named colors](Parity/Support.md#named-colors), default font access, drawing without a font file and initial TrueType loading | R5 finishes [font and text support](Parity/Text.md). |
| #64, #65 and #77 | Direct sprite diagnostics, host event forwarding and actionable scope errors for shapes and overlays | R3 covers library-managed controllers and gestures. R4 finishes [2D drawing](Parity/Shapes.md). |
| #81, #67, #82 and #68 | Solid meshes, optional directional lighting, filtering and one external scene | R6 covers the remaining [3D operations](Parity/Models.md), including materials and animation. |

A subset can pass its ticket while the full row remains Partial. #68 uses the simple loop by default and shows where to switch to explicit control and host events. #69 and #70 check both loop paths alongside the R2 targets and these subsets. Each record needs an example, an observed result and a reviewed revision.

## Developer experience

Release 2 can break source and binary compatibility. Choose the clearest Jai interface for someone writing a game today. Names, parameters, result types, data layouts, build commands and defaults can change. Keep useful behavior available. Drop obsolete names and compatibility wrappers.

- Start with a complete caller. Read the pointer example, then try adding a sprite, handling a missing asset, switching to a 3D view and drawing an overlay. Keep the common case short. Make optional controls discoverable through the same names, argument conventions and diagnostics.
- Show the simple loop in the first-use guide with automatic polling and current frame timing. Keep iteration and resource ownership with the caller. Document skipping, visible diagnostics and safe cleanup after an early return or failed draw, alongside the explicit frame and host-event paths. Choose the spelling by compiling real Jai callers.
- Show how the caller owns the loop, handles errors and releases resources. Prefer a helpful default over required configuration. A shorter example that hides failure handling, allocation or cleanup does not pass.
- When an interface changes, migrate affected examples, fixtures, benchmarks, tools, documentation and verification scenarios in that ticket. Delete superseded paths and checks that only enforce obsolete syntax. Preserve behavioral coverage. Record the replacement with a short before and after example. Keep external game edits outside this release.
- A fresh reviewer must try the documented workflow without private implementation knowledge. Record false starts, confusing choices and any need to read backend code. Fix avoidable friction and repeat the task. Judge the whole experience, including recovery from mistakes.

## Functionality and evidence

On Vulkan, keep scalar and bulk drawing, culling, ordering, clipping, targets, effects, text, input and audio usable. Ordinary drawing requires no native graphics objects or SDL types. Callers can still manage their own events and resources.

Run each reference program on its recorded revision. Run the equivalent current program on the candidate. Match settings explicitly for pixel, lifetime and input checks. Document and verify intentional default changes separately. Inspect actual Vulkan images and submitted work. Record the backend and any remaining Direct3D 12 gaps on each parity row. Require complete evidence for both backends before marking a cross-backend row Verified.

## Performance comparisons

R2 preserves the M10 and M11 references and the #70 build. For M12 and static mesh storage, the
[R2b comparison policy](Release-2b.md#m12-comparison-policy) takes precedence over the baseline,
sampling, uncertainty and upload rules below. Keep the original rules for the separately authorized overlap investigation.

- Compare #94 directly with #70 on both APIs. Section C decides whether #100 repeats that comparison.
- Use ten alternating pairs per full block. Check all 1,274 metrics for repeated regressions.
  Apply section A to blocking uncertainty, long frames and confirmations. Qualify the method on section D's host first.
- Static mesh storage adds [startup budgets](Mesh-storage.md#startup-costs) and
  [its own references](Mesh-storage.md#revisions-to-compare). The direct comparisons with M10 and M11 run once, there.

#54 proves the command on the existing workloads. #72 adds the distinct-handle scenes and repeats the comparison. #56 reviews the complete M10 baseline. Retain all workloads in later runs.

1. Use a known revision for the initial controls. After each phase review, retain its baseline. Compare the R2b work against the #70 R2 release where supported and the finished storage work against the reviewed M10 and M11 baselines too. Document unsupported combinations and use the corresponding measured build for each backend. Compare each change against its immediate predecessor as well. Build the matching driver for each revision. Hold the workload, inputs, timing boundaries and completed work constant. Reject comparisons that change the work. Record source and binary identities, compiler flags, driver, GPU, display, focus, load, resolution, presentation settings, frames in flight, scene and input hashes.
2. Check images and submitted work outside timing. Include the original full and sparse quad cases, large static geometry, a burst of uploads and, from #72 onward, the distinct-handle scenes. Keep startup, peak memory and transfers separate from steady rendering. Turn off tracing and validation during timing.
3. Alternate baseline and candidate for at least five paired launches per backend and mode. Warm up each run. Fix and publish sample counts in advance. Keep per-frame samples, errors and outliers. Report the median and range of per-run medians, p95 and p99. Record CPU submission, slot wait, acquisition, presentation and whole-frame intervals separately. Label unavailable measurements.
4. Measure normal foreground presentation, serialized completed frames and sustained throughput separately. For the last mode, include the final completion wait in total elapsed time. Never insert a per-frame drain into the overlap test. A fence wait measures time blocked on the CPU. GPU duration needs GPU timestamps.
5. Before benchmarking a change, calibrate a noise band from repeated same-revision pairs. Publish the calculation and limits for each metric. Hold them fixed for the candidate. Reject mismatched work or missing evidence. Repeat a suspected regression in an independent block. A repeated slowdown beyond the band in a required metric blocks acceptance. Resolve unstable results before claiming a gain.
6. For static mesh storage, require a reproducible large-mesh improvement on a host with a demonstrated bandwidth problem. Keep one slot in R2. For a later overlap trial require better completed throughput or paced frame times beyond noise, with no regression in paced p95 or p99, correctness or the agreed queue bound. Record the memory and latency tradeoff. Do not assert input-to-display latency from CPU timings.

## Release decision

#69 runs the [R2 Windows Vulkan checklist](../../verification/scenarios/release-2.md) at one clean revision. #70 independently reproduces the public workflow, inspects rendered results and records the verdict, limitations and baseline. Keep R2 open for missing functional evidence, resource errors or severe regressions that prevent use. Follow the [M12 order](Release-2b.md#scope-and-order) for the remaining checks. #100 verifies the candidate before #80 reviews it independently. A local pass does not publish a release.

## Conditional frame overlap

These three issues are **outside R2 and R2b**. Keep them Ready and unclaimed unless #70 has passed, #80 found a reproducible stall that persists on the current build, and the user starts this separate investigation. The later library releases do not depend on it.

- [#59 Overlap Vulkan frames safely](https://github.com/markinspencer/mrknlib/issues/59)
- [#60 Overlap Direct3D 12 frames safely](https://github.com/markinspencer/mrknlib/issues/60)
- [#79 Review bounded frame overlap](https://github.com/markinspencer/mrknlib/issues/79) **Independent review**

#79 retains the multi-frame lifetime, solid mesh and sampler checks. Compare the same work at one and two slots. A shorter wait at one stage can move the delay elsewhere. Reject any change that fails the [performance comparisons](#performance-comparisons).
