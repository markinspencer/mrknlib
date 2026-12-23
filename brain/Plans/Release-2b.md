# Release 2b · Direct3D 12 and performance

Deliver the [R2 project](Release-2.md) from the same Jai source on both Windows renderers. Verify the cost and benefit of GPU-local static mesh storage. Keep one frame slot throughout.

## Scope and order

The [R2b milestone](https://github.com/markinspencer/mrknlib/milestone/22) has five M12 tasks. Start only after [#70](https://github.com/markinspencer/mrknlib/issues/70) passes and the user authorizes R2b. Follow this order.

1. [#93 Complete Direct3D 12 support for the R2 features](https://github.com/markinspencer/mrknlib/issues/93). Use the #70 inventory to close implementation gaps. Rebuild the external projects, repeat R2 functional and failure scenarios and inspect actual output on both APIs.
2. [#94 Verify deferred performance comparisons before GPU storage changes](https://github.com/markinspencer/mrknlib/issues/94). Investigate unstable controls and short clock intervals. Recheck #63 findings and run the deferred #66 caller, #67 lighting, #82 sampling and #69–#70 performance comparisons. Record both renderers at an independently reviewed pre-storage revision.
3. [#57 Stage immutable mesh uploads safely](https://github.com/markinspencer/mrknlib/issues/57). Check first use, copy visibility, allocation failure, retirement and capacity limits on both renderers.
4. [#58 Keep static meshes in GPU-local memory](https://github.com/markinspencer/mrknlib/issues/58). Demonstrate placement and a reproducible improvement on a host with a measured bandwidth bottleneck. Check fallback, memory cost and frame tails.
5. [#80 Review memory and frame pacing](https://github.com/markinspencer/mrknlib/issues/80). A fresh reviewer repeats both-backend comparisons and the external workflow on the integrated revision. Complete the [full Windows checklist](../../verification/scenarios/windows.md), including regression checks and release evidence. Record the phase reflection before closing.

## Evidence and decision

Keep the reviewed M10 and M11 sources, the exact #70 Vulkan release and the two-backend #94 reference. Measure storage changes against the [required revisions and immediate predecessors](Release-2.md#performance-comparisons). Reuse results only for identical inputs, environment and revision where fresh measurement is not required. Preserve distinct caller, geometry, image, upload, memory and timing evidence.

Use the [comparison procedure](../../verification/scenarios/benchmark.md#compare-revisions). Record the full-run reason before queueing. Keep calibration, all workloads, both comparison blocks, matched settings, original thresholds and required repeats. A smoke result or unfinished run cannot clear a performance requirement. Resolve repeated slowdowns and missing, invalid or inconclusive required evidence before acceptance. Record the exact candidate, independent verdict, supported combinations and remaining limitations.

[Frame overlap](Release-2.md#conditional-frame-overlap), game work and publication require separate authorization.
