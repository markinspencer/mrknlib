---
status: Ready
priority: High
milestone: M10 Baselines
depends_on: [T-055, T-076]
owner:
question:
reviewer:
---

## Outcome

Give a maintainer one local command to compare two revisions on each Windows backend and distinguish a real regression from a busy desktop.

## Scope

Extend `verification/benchmark.py` and its scenario. Automate clean builds, untimed correctness checks, alternating timings and a machine-readable verdict. Keep the reference, paired and visibility comparisons. Build each benchmark with its matching revision and compare equivalent work across API changes. Use separate runs for normal presentation, one completed frame at a time and sustained throughput with a final drain.

## Acceptance checks

- [ ] Run the [comparison protocol](../Plans/Release-2.md#performance-comparisons) on a known revision against itself. Save raw samples, metadata and a readable report for every existing workload on each backend. T-077 adds the distinct-mesh cases after this command works. A noisy comparison must not claim improvement.
- [ ] Use a deliberately slower disposable build, then a truncated sample set, a changed camera, mismatched backend, stale artifact and a wrong image. Distinguish regression from invalid evidence. Each must stop a release check with the reason and a nonzero exit.
- [ ] Repeat with the originals. Check the verdict against independently computed median, p95, p99 and spread. Preserve outliers, counts, missing timing labels and separate submit, wait and present intervals. Compare a pair of drivers with different call syntax and identical work. Accept the pair after confirming matching inputs, images and timing boundaries. Reject it if either driver omits a draw or a completion wait.
- [ ] Wire the command into the Windows release checks and run it automatically for renderer changes during an authorized run. Document baseline provenance, comparison limits and how to rerun a failure. A host without a usable GPU or the requested presentation mode must identify the missing result.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Windows checks](../../verification/scenarios/windows.md)

## Human input

## Checkpoint

## Progress and verification
