---
status: Ready
priority: High
milestone: M11 GPU memory and frame pacing
depends_on: [T-061, T-062]
owner:
question:
reviewer:
---

## Outcome

An independent reviewer can see which gains come from residency and which come from overlapping frames.

## Scope

Audit the integrated M11 revision on both Windows backends with the M10 caller and performance baselines. Separate diagnostics from release timings.

## Acceptance checks

- [ ] Recheck final buffer placement, copies, frame overlap and retirement using traces and rendered output. Exercise pending release, failed submission and resize with more than one frame outstanding.
- [ ] Repeat baseline, residency-only and candidate comparisons with the same camera, work and device. Check startup and memory cost alongside sustained throughput and slow paced frames. Reject a default chosen solely by average FPS.
- [ ] Have a fresh reviewer verify both results, limitations and the default decision. Record exact revisions, evidence and verdict. Fix failures and repeat the affected tests before M12.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Geometry checks](../../verification/scenarios/geometry.md) · [Windows checks](../../verification/scenarios/windows.md)

## Human input

## Checkpoint

## Progress and verification
