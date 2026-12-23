# Benchmark verification

Before scheduling a full comparison, name the performance question or the
requirement it answers. During iteration, run focused correctness checks.
Inspect rendered output on every affected backend. Use a short smoke run to
exercise the comparison or reproduce an obvious slowdown. A smoke run cannot
establish a performance gain or rule out a regression.

Use the full sample plan when a task, phase or release requires it, when a
change puts performance at risk, or before making a performance claim. Follow
the [comparison requirements](Plans/Release-2.md#performance-comparisons),
including every required baseline and repeat. Resolve noise or mismatched
work before drawing conclusions.

For review, recompute results from saved samples when possible. Reuse evidence
only if it covers the required revision, inputs, workloads and environment.
Run fresh measurements whenever required or when the evidence is uncertain.

## Local observation

On 2026-12-22 on Windows x64, a full Vulkan and Direct3D 12 comparison of a
revision against itself took 60.3 minutes and was inconclusive. It used 15
warmup and 100 measured frames per workload. A separate smoke run with 2
warmup and 3 measured frames took 7.4 minutes and caught an intentional
slowdown. Both used five pairs per block. These times describe the cost of
two different checks. They do not measure a renderer speedup.

To recheck the cost, use the [benchmark scenario](../verification/scenarios/benchmark.md).
Record elapsed time from the run plan to the final report. Compare runs with
the same revisions, backends, workloads and host conditions.
