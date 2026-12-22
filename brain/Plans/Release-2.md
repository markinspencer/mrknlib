# Release 2 backlog

Build a standalone Jai project with a timed sprite, a label and a 3D view. Move the package, fix a missing asset and recover from an invalid draw. Keep the same source on Windows x64 with Vulkan and Direct3D 12.

[Roadmap](Roadmap.md) · [Parity tracker](Parity.md) · [API review](API-review.md) · [Task board](../Dashboard.base) · [Release 1 record](Backlog.md)

For package paths, timing, images and fonts, start with the [Jai reuse audit](Parity/Jai.md#first-decisions). Keep any temporary compiler dependencies private under the [product specification](Specification.md#official-jai-and-the-temporary-compiler).

## Scope and order

The four milestone lists below define **26 tickets**. Exclude the planning records T-054 and T-076 and the conditional follow-up. T-055 and T-057 already have reviewed baselines. Keep their observations and rerun affected checks if inputs change.

After explicit authorization, start with T-056. Follow [project coordination](../../AGENTS.md) and each ticket's prerequisites. Run disjoint work in parallel. Serialize edits to shared files, desktop captures and timings on a shared GPU. The [Release 1 prompt](Start.md) applies only to R1.

Each milestone ends with a fresh review of the combined result. A missing or failed review blocks the next milestone. Fix the cause and repeat affected checks. No game work, publication or change to the remote is part of this plan.

### M10 Baselines

Use the existing external caller and reusable grid as references. Compare clean revisions under matching conditions. Separate the cost of many distinct handles from the cost of many instances of one object.

- [T-057 Design the first drawing experience](../Tasks/T-057%20Design%20the%20first%20drawing%20experience.md)
- [T-055 Benchmark a large reusable mesh](../Tasks/T-055%20Benchmark%20a%20large%20reusable%20mesh.md)
- [T-056 Compare performance against a known revision](../Tasks/T-056%20Compare%20performance%20against%20a%20known%20revision.md)
- [T-077 Measure scenes with many distinct meshes](../Tasks/T-077%20Measure%20scenes%20with%20many%20distinct%20meshes.md)
- [T-058 Review the performance and API baselines](../Tasks/T-058%20Review%20the%20performance%20and%20API%20baselines.md) **Independent review**

### M11 Developer experience

Preserve one public import during T-083. Then work on the package, renderer data, frame lifetime and events. Asset tasks build on the package. Timing and sprite diagnostics follow frame recovery. Include the mixed 3D scene in this review, before storage changes.

- [T-083 Separate the public module from renderer internals](../Tasks/T-083%20Separate%20the%20public%20module%20from%20renderer%20internals.md)
- [T-064 Build and locate shaders outside the checkout](../Tasks/T-064%20Build%20and%20locate%20shaders%20outside%20the%20checkout.md)
- [T-065 Query the active renderer as data](../Tasks/T-065%20Query%20the%20active%20renderer%20as%20data.md)
- [T-066 Recover from an unfinished frame](../Tasks/T-066%20Recover%20from%20an%20unfinished%20frame.md)
- [T-067 Return sprite diagnostics with the draw result](../Tasks/T-067%20Return%20sprite%20diagnostics%20with%20the%20draw%20result.md)
- [T-068 Share one SDL event stream with the host](../Tasks/T-068%20Share%20one%20SDL%20event%20stream%20with%20the%20host.md)
- [T-078 Expose frame timing and a frame rate limit](../Tasks/T-078%20Expose%20frame%20timing%20and%20a%20frame%20rate%20limit.md)
- [T-079 Load PNG and JPEG textures](../Tasks/T-079%20Load%20PNG%20and%20JPEG%20textures.md)
- [T-080 Draw with named colors and a default font](../Tasks/T-080%20Draw%20with%20named%20colors%20and%20a%20default%20font.md)
- [T-081 Load and measure TrueType fonts](../Tasks/T-081%20Load%20and%20measure%20TrueType%20fonts.md)
- [T-082 Diagnose drawing in the wrong scope](../Tasks/T-082%20Diagnose%20drawing%20in%20the%20wrong%20scope.md)
- [T-069 Review the external developer workflow](../Tasks/T-069%20Review%20the%20external%20developer%20workflow.md) **Independent review**

### M12 GPU memory and frame pacing

Measure a single frame slot before and after changing static mesh storage. Require safe uploads, unchanged images and a demonstrated gain on the bandwidth-limited workload. Record residual waits. A second slot is outside this milestone.

- [T-059 Stage immutable mesh uploads safely](../Tasks/T-059%20Stage%20immutable%20mesh%20uploads%20safely.md)
- [T-060 Keep static meshes in GPU-local memory](../Tasks/T-060%20Keep%20static%20meshes%20in%20GPU-local%20memory.md)
- [T-063 Review memory and frame pacing](../Tasks/T-063%20Review%20memory%20and%20frame%20pacing.md) **Independent review**

### M13 Mesh drawing and release verification

Remove the placeholder texture first. Lighting and filtering can then proceed independently where files permit. Extend the M11 project with both, replay the complete checks and obtain the final verdict.

- [T-070 Draw solid meshes without a placeholder texture](../Tasks/T-070%20Draw%20solid%20meshes%20without%20a%20placeholder%20texture.md)
- [T-071 Light meshes from vertex normals](../Tasks/T-071%20Light%20meshes%20from%20vertex%20normals.md)
- [T-072 Choose texture filtering per mesh draw](../Tasks/T-072%20Choose%20texture%20filtering%20per%20mesh%20draw.md)
- [T-073 Show a complete external 3D caller](../Tasks/T-073%20Show%20a%20complete%20external%203D%20caller.md)
- [T-074 Verify the Release 2 Windows candidate](../Tasks/T-074%20Verify%20the%20Release%202%20Windows%20candidate.md)
- [T-075 Review Release 2 on both renderers](../Tasks/T-075%20Review%20Release%202%20on%20both%20renderers.md) **Independent review**

## What counts toward parity

| R2 work | Proof required for R2 | Later work |
| --- | --- | --- |
| T-066 and T-078 | [Core](Parity/Core.md) frame begin and end, explicit polling, skipped frames and presentation errors, elapsed time, delta time, FPS and a removable cap | R3 finishes input and camera controls. R4 adds clearing within a pass. |
| T-079 | PNG and JPEG files through the public texture loader, with existing BMP and RGBA behavior preserved | R4 finishes [image and texture operations](Parity/Textures.md). |
| T-080 and T-081 | [Named colors](Parity/Support.md#named-colors), default font access, drawing without a font file and initial TrueType loading | R5 finishes [font and text support](Parity/Text.md). |
| T-067, T-068 and T-082 | Direct sprite diagnostics, host event forwarding and actionable scope errors for shapes and overlays | R3 covers library-managed controllers and gestures. R4 finishes [2D drawing](Parity/Shapes.md). |
| T-070 through T-073 | Solid meshes, optional directional lighting, filtering and one external scene | R6 covers the remaining [3D operations](Parity/Models.md), including materials and animation. |

A subset can pass its ticket while the full row remains Partial. T-074 and T-075 check both the R2 targets and these subsets. Each record needs an example, an observed result and a reviewed revision.

## Developer experience

Release 2 can break source and binary compatibility. Choose the clearest Jai interface for someone writing a game today. Names, parameters, result types, data layouts, build commands and defaults can change. Keep useful behavior available. Drop obsolete names and compatibility wrappers.

- Start with a complete caller. Read the pointer example, then try adding a sprite, handling a missing asset, switching to a 3D view and drawing an overlay. Keep the common case short. Make optional controls discoverable through the same names, argument conventions and diagnostics.
- Show how the caller owns the loop, handles errors and releases resources. Prefer a helpful default over required configuration. A shorter example that hides failure handling, allocation or cleanup does not pass.
- When an interface changes, migrate affected examples, fixtures, benchmarks, tools, documentation and verification scenarios in that ticket. Delete superseded paths and checks that only enforce obsolete syntax. Preserve behavioral coverage. Record the replacement with a short before and after example. Keep external game edits outside this release.
- A fresh reviewer must try the documented workflow without private implementation knowledge. Record false starts, confusing choices and any need to read backend code. Fix avoidable friction and repeat the task. Judge the whole experience, including recovery from mistakes.

## Functionality and evidence

Keep Vulkan and Direct3D 12, scalar and bulk drawing, culling, ordering, clipping, targets, effects, text, input and audio usable. Ordinary drawing requires no native graphics objects or SDL types. Callers can still manage their own events and resources.

Run each reference program on its recorded revision. Run the equivalent current program on the candidate. Match settings explicitly for pixel, lifetime, input and performance checks. Document and verify intentional default changes separately. Apply the Windows checklist to the current API and keep the original failure cases meaningful.

## Performance comparisons

T-056 proves the command on the existing workloads. T-077 adds the distinct-handle scenes and repeats the comparison. T-058 reviews the complete M10 baseline. Retain all workloads in later runs.

1. Use a known revision for the initial controls. After each milestone review, retain its baseline. Compare storage changes against both the reviewed M10 baseline and the M11 revision just before storage changes. Compare each change against its immediate predecessor as well. Build the matching driver for each revision. Hold the workload, inputs, timing boundaries and completed work constant. Reject comparisons that change the work. Record source and binary identities, compiler flags, driver, GPU, display, focus, load, resolution, presentation settings, frames in flight, scene and input hashes.
2. Check images and submitted work outside timing. Include the original full and sparse quad cases, large static geometry, a burst of uploads and, from T-077 onward, the distinct-handle scenes. Keep startup, peak memory and transfers separate from steady rendering. Turn off tracing and validation during timing.
3. Alternate baseline and candidate for at least five paired launches per backend and mode. Warm up each run. Fix and publish sample counts in advance. Keep per-frame samples, errors and outliers. Report the median and range of per-run medians, p95 and p99. Record CPU submission, slot wait, acquisition, presentation and whole-frame intervals separately. Label unavailable measurements.
4. Measure normal foreground presentation, serialized completed frames and sustained throughput separately. For the last mode, include the final completion wait in total elapsed time. Never insert a per-frame drain into the overlap test. A fence wait measures time blocked on the CPU. GPU duration needs GPU timestamps.
5. Before benchmarking a change, calibrate a noise band from repeated same-revision pairs. Publish the calculation and limits for each metric. Hold them fixed for the candidate. Reject mismatched work or missing evidence. Repeat a suspected regression in an independent block. A repeated slowdown beyond the band in a required metric blocks acceptance. Resolve unstable results before claiming a gain.
6. Require a reproducible large-mesh improvement on a host with a demonstrated bandwidth problem. Keep one slot in R2. For a later overlap trial require better completed throughput or paced frame times beyond noise, with no regression in paced p95 or p99, correctness or the agreed queue bound. Record the memory and latency tradeoff. Do not assert input-to-display latency from CPU timings.

## Release decision

Run the [Windows checklist](../../verification/scenarios/windows.md) with the migrated examples. Both the checklist and the new scenarios must pass on both backends at the same source revision. T-074 records the evidence. T-075 verifies it independently. Keep the release open if a required result is missing. A local pass does not publish a release.

## Conditional frame overlap

These three cards are **outside R2**. Keep them Ready and unclaimed unless T-075 has passed, T-063 found a reproducible stall that persists on the current build, and the user starts this separate investigation. The later library releases do not depend on it.

- [T-061 Overlap Vulkan frames safely](../Tasks/T-061%20Overlap%20Vulkan%20frames%20safely.md)
- [T-062 Overlap Direct3D 12 frames safely](../Tasks/T-062%20Overlap%20Direct3D%2012%20frames%20safely.md)
- [T-084 Review bounded frame overlap](../Tasks/T-084%20Review%20bounded%20frame%20overlap.md) **Independent review**

T-084 retains the multi-frame lifetime, solid mesh and sampler checks. Compare the same work at one and two slots. A shorter wait at one stage can move the delay elsewhere. Reject any change that fails the [performance comparisons](#performance-comparisons).
