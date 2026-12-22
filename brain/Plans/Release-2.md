# Release 2 backlog

Make the first window easy to build and the next drawing call easy to guess. Support larger scenes without asking game code to manage GPU memory or synchronization.

This plan covers 21 tickets across four milestones. It carries forward Windows x64, Vulkan and Direct3D 12. The [API and performance review](API-review.md) explains the choices. The [board](../Dashboard.base) holds status, ownership, dependencies and evidence. [Release 1](Backlog.md) remains a separate record.

## Scope and order

Only the links under M10 through M13 define Release 2. T-054 records planning. Recording a ticket grants no permission to implement it. The [Release 1 prompt](Start.md) still applies only to Release 1.

After explicit authorization, follow the [coordinator rules](../../AGENTS.md). Start with T-057. Run T-055 alongside it when capacity allows. Follow the milestone order below even when task numbers run out of order. Claim only Ready notes whose prerequisites are Complete. Give each worker a separate branch and scope. Schedule independent work in parallel. Serialize edits to the same file, desktop captures and GPU timings on a shared device.

End each milestone with a fresh independent review of the combined result. A failed or missing review blocks the next milestone. Fix the cause and repeat affected checks. Escalate genuine decisions or missing authority. No routine human approval is needed. Product changes outside these cards, game edits and publication require separate direction.

### M10 Baselines

- [T-057 Design the first drawing experience](../Tasks/T-057%20Design%20the%20first%20drawing%20experience.md)
- [T-055 Benchmark a large reusable mesh](../Tasks/T-055%20Benchmark%20a%20large%20reusable%20mesh.md)
- [T-056 Compare performance against a known revision](../Tasks/T-056%20Compare%20performance%20against%20a%20known%20revision.md)
- [T-058 Review the performance and API baselines](../Tasks/T-058%20Review%20the%20performance%20and%20API%20baselines.md) **Automatic review**

### M11 Developer experience

- [T-064 Build and locate shaders outside the checkout](../Tasks/T-064%20Build%20and%20locate%20shaders%20outside%20the%20checkout.md)
- [T-065 Query the active renderer as data](../Tasks/T-065%20Query%20the%20active%20renderer%20as%20data.md)
- [T-066 Recover from an unfinished frame](../Tasks/T-066%20Recover%20from%20an%20unfinished%20frame.md)
- [T-067 Return sprite diagnostics with the draw result](../Tasks/T-067%20Return%20sprite%20diagnostics%20with%20the%20draw%20result.md)
- [T-068 Share one SDL event stream with the host](../Tasks/T-068%20Share%20one%20SDL%20event%20stream%20with%20the%20host.md)
- [T-069 Review the external developer workflow](../Tasks/T-069%20Review%20the%20external%20developer%20workflow.md) **Automatic review**

### M12 GPU memory and frame pacing

- [T-059 Stage immutable mesh uploads safely](../Tasks/T-059%20Stage%20immutable%20mesh%20uploads%20safely.md)
- [T-060 Keep static meshes in GPU-local memory](../Tasks/T-060%20Keep%20static%20meshes%20in%20GPU-local%20memory.md)
- [T-061 Overlap Vulkan frames safely](../Tasks/T-061%20Overlap%20Vulkan%20frames%20safely.md)
- [T-062 Overlap Direct3D 12 frames safely](../Tasks/T-062%20Overlap%20Direct3D%2012%20frames%20safely.md)
- [T-063 Review memory and frame pacing](../Tasks/T-063%20Review%20memory%20and%20frame%20pacing.md) **Automatic review**

### M13 Mesh drawing and release verification

- [T-070 Draw solid meshes without a placeholder texture](../Tasks/T-070%20Draw%20solid%20meshes%20without%20a%20placeholder%20texture.md)
- [T-071 Light meshes from vertex normals](../Tasks/T-071%20Light%20meshes%20from%20vertex%20normals.md)
- [T-072 Choose texture filtering per mesh draw](../Tasks/T-072%20Choose%20texture%20filtering%20per%20mesh%20draw.md)
- [T-073 Show a complete external 3D caller](../Tasks/T-073%20Show%20a%20complete%20external%203D%20caller.md)
- [T-074 Verify the Release 2 Windows candidate](../Tasks/T-074%20Verify%20the%20Release%202%20Windows%20candidate.md)
- [T-075 Review Release 2 on both renderers](../Tasks/T-075%20Review%20Release%202%20on%20both%20renderers.md) **Automatic review**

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

1. Record the reviewed M10 baseline and the M11 revision just before storage changes. Compare each change against its immediate predecessor as well. Build the matching driver for each revision. Hold the workload, inputs, timing boundaries and completed work constant. Reject comparisons that change the work. Record source and binary identities, compiler flags, driver, GPU, display, focus, load, resolution, presentation settings, frames in flight, scene and input hashes.
2. Check images and submitted work outside timing. Include the original full and sparse quad cases, large static geometry and a burst of uploads. Keep startup, peak memory and transfers separate from steady rendering. Turn off tracing and validation during timing.
3. Alternate baseline and candidate for at least five paired launches per backend and mode. Warm up each run. Fix and publish sample counts in advance. Keep per-frame samples, errors and outliers. Report the median and range of per-run medians, p95 and p99. Record CPU submission, slot wait, acquisition, presentation and whole-frame intervals separately. Label unavailable measurements.
4. Measure normal foreground presentation, serialized completed frames and sustained throughput separately. For the last mode, include the final completion wait in total elapsed time. Never insert a per-frame drain into the overlap test. A fence wait measures time blocked on the CPU. GPU duration needs GPU timestamps.
5. Before benchmarking a change, calibrate a noise band from repeated same-revision pairs. Publish the calculation and limits for each metric. Hold them fixed for the candidate. Reject mismatched work or missing evidence. Repeat a suspected regression in an independent block. A repeated slowdown beyond the band in a required metric blocks acceptance. Resolve unstable results before claiming a gain.
6. Require a reproducible large-mesh improvement on a host with a demonstrated bandwidth problem. For frame overlap, retain the single-slot default unless throughput or waits improve beyond noise without a regression in paced p95 or p99, correctness or the agreed queue bound. Record the memory and latency tradeoff. Do not assert input-to-display latency from CPU timings.

## Release decision

Run the [Windows checklist](../../verification/scenarios/windows.md) with the migrated examples. Both the checklist and the new scenarios must pass on both backends at the same source revision. T-074 records the evidence. T-075 verifies it independently. Keep the release open if a required result is missing. A local pass does not publish a release.
