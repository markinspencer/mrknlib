# Release 2 backlog

Build a standalone Jai project with a timed sprite, a label and a 3D view. Move the package, fix a missing asset and recover from an invalid draw. Keep the same source on Windows x64 with Vulkan and Direct3D 12.

[Roadmap](Roadmap.md) · [Parity tracker](Parity.md) · [API review](API-review.md) · [Task board](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) · [Release 1 record](Backlog.md)

For package paths, timing, images and fonts, start with the [Jai reuse audit](Parity/Jai.md#first-decisions). Keep any temporary compiler dependencies private under the [product specification](Specification.md#official-jai-and-the-temporary-compiler).

## Scope and order

The four milestone lists below define **26 tickets**. Exclude the planning records T-054 and T-076 and the conditional follow-up. T-055 and T-057 already have reviewed baselines. Keep their observations and rerun affected checks if inputs change.

After explicit authorization, start with T-056. Follow [project coordination](../../AGENTS.md) and each ticket's prerequisites. Run disjoint work in parallel. Serialize edits to shared files, desktop captures and timings on a shared GPU. The [Release 1 prompt](Start.md) applies only to R1.

Each milestone ends with a fresh review of the combined result. A missing or failed review blocks the next milestone. Fix the cause and repeat affected checks. No game work, publication or change to the remote is part of this plan.

### M10 Baselines

Use the existing external caller and reusable grid as references. Compare clean revisions under matching conditions. Separate the cost of many distinct handles from the cost of many instances of one object.

- [T-057 Design the first drawing experience](https://github.com/markinspencer/mrknlib/issues/55)
- [T-055 Benchmark a large reusable mesh](https://github.com/markinspencer/mrknlib/issues/53)
- [T-056 Compare performance against a known revision](https://github.com/markinspencer/mrknlib/issues/54)
- [T-077 Measure scenes with many distinct meshes](https://github.com/markinspencer/mrknlib/issues/72)
- [T-058 Review the performance and API baselines](https://github.com/markinspencer/mrknlib/issues/56) **Independent review**

### M11 Developer experience

Preserve one public import during T-083. Then work on the package, renderer data, frame lifetime and events. Asset tasks build on the package. Timing and sprite diagnostics follow frame recovery. Include the mixed 3D scene in this review, before storage changes.

- [T-083 Separate the public module from renderer internals](https://github.com/markinspencer/mrknlib/issues/78)
- [T-064 Build and locate shaders outside the checkout](https://github.com/markinspencer/mrknlib/issues/61)
- [T-065 Query the active renderer as data](https://github.com/markinspencer/mrknlib/issues/62)
- [T-066 Recover from an unfinished frame](https://github.com/markinspencer/mrknlib/issues/63)
- [T-067 Return sprite diagnostics with the draw result](https://github.com/markinspencer/mrknlib/issues/64)
- [T-068 Share one SDL event stream with the host](https://github.com/markinspencer/mrknlib/issues/65)
- [T-078 Expose frame timing and a frame rate limit](https://github.com/markinspencer/mrknlib/issues/73)
- [T-079 Load PNG and JPEG textures](https://github.com/markinspencer/mrknlib/issues/74)
- [T-080 Draw with named colors and a default font](https://github.com/markinspencer/mrknlib/issues/75)
- [T-081 Load and measure TrueType fonts](https://github.com/markinspencer/mrknlib/issues/76)
- [T-082 Diagnose drawing in the wrong scope](https://github.com/markinspencer/mrknlib/issues/77)
- [T-069 Review the external developer workflow](https://github.com/markinspencer/mrknlib/issues/66) **Independent review**

### M12 GPU memory and frame pacing

Measure a single frame slot before and after changing static mesh storage. Require safe uploads, unchanged images and a demonstrated gain on the bandwidth-limited workload. Record residual waits. A second slot is outside this milestone.

- [T-059 Stage immutable mesh uploads safely](https://github.com/markinspencer/mrknlib/issues/57)
- [T-060 Keep static meshes in GPU-local memory](https://github.com/markinspencer/mrknlib/issues/58)
- [T-063 Review memory and frame pacing](https://github.com/markinspencer/mrknlib/issues/80) **Independent review**

### M13 Mesh drawing and release verification

Remove the placeholder texture first. Lighting and filtering can then proceed independently where files permit. Extend the M11 project with both, replay the complete checks and obtain the final verdict.

- [T-070 Draw solid meshes without a placeholder texture](https://github.com/markinspencer/mrknlib/issues/81)
- [T-071 Light meshes from vertex normals](https://github.com/markinspencer/mrknlib/issues/67)
- [T-072 Choose texture filtering per mesh draw](https://github.com/markinspencer/mrknlib/issues/82)
- [T-073 Show a complete external 3D caller](https://github.com/markinspencer/mrknlib/issues/68)
- [T-074 Verify the Release 2 Windows candidate](https://github.com/markinspencer/mrknlib/issues/69)
- [T-075 Review Release 2 on both renderers](https://github.com/markinspencer/mrknlib/issues/70) **Independent review**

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

These three issues are **outside R2**. Keep them Ready and unclaimed unless T-075 has passed, T-063 found a reproducible stall that persists on the current build, and the user starts this separate investigation. The later library releases do not depend on it.

- [T-061 Overlap Vulkan frames safely](https://github.com/markinspencer/mrknlib/issues/59)
- [T-062 Overlap Direct3D 12 frames safely](https://github.com/markinspencer/mrknlib/issues/60)
- [T-084 Review bounded frame overlap](https://github.com/markinspencer/mrknlib/issues/79) **Independent review**

T-084 retains the multi-frame lifetime, solid mesh and sampler checks. Compare the same work at one and two slots. A shorter wait at one stage can move the delay elsewhere. Reject any change that fails the [performance comparisons](#performance-comparisons).
