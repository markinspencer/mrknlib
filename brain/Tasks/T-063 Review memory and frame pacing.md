---
status: Ready
priority: High
milestone: M12 GPU memory and frame pacing
depends_on: [T-060]
owner:
question:
reviewer:
---

## Outcome

An independent reviewer can isolate the effect of mesh placement and determine whether the current frame schedule still blocks useful work.

## Scope

Audit the integrated M12 revision on both Windows backends using current callers, the M10 workloads and the M11 pre-upload reference. Separate diagnostics from release timings.

## Acceptance checks

- [ ] Trace final buffer placement, copies and retirement. Inspect rendered output while releasing queued resources, cancelling, resizing and recovering from a failed submission. Repeat the simple and host-driven T-069 examples on both renderers. Keep one slot throughout this comparison.
- [ ] Repeat the M10, M11 and GPU-local comparisons with the same camera, work and device. Include diverse mesh handles, uploads, startup, memory, throughput and slow paced frames. Reject a decision based on average FPS alone.
- [ ] Locate any remaining stall in submission, acquisition, waiting or presentation. Repeat the slow case in an independent block. Record the evidence for or against investigating overlap. Keep two-slot checks in the [separate review](T-084%20Review%20bounded%20frame%20overlap.md).
- [ ] Have a fresh reviewer verify both renderers, limitations and the scheduling recommendation. Record exact revisions, evidence and verdict. Fix failures and repeat the affected tests before M13.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Geometry checks](../../verification/scenarios/geometry.md) · [Windows checks](../../verification/scenarios/windows.md)

## Human input

## Checkpoint

## Progress and verification
