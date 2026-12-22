---
status: In progress
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-034]
owner: M7 independent review
question:
reviewer:
---

## Outcome

An independent reviewer can reproduce the claimed savings and their limits.

## Scope

Compare the reference and optimized paths with identical scenes, settings and visibility. Do not infer faster rendering from draw counts alone.

## Acceptance checks

- [ ] Repeat paired runs at each workload size. Check images, visible counts, native draws and median and p95 times against recorded variance.
- [ ] Investigate regressions outside the observed noise. Retain the simpler path when an optimization lacks a defensible benefit and document the decision.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Review all M7 work on main 3f315dd and the assignment commit.
m7_windows owns Windows Vulkan captures, traces and paired timings.
m7_numbers owns independent pixels, counts, statistics and variance.
m7_design owns architecture, API, regressions and a separate check of
the cost tradeoffs. Use separate clean exports under the local
T-035 run folder. Serialize device checks, investigate regressions
and require independent verdicts on the same revision.

## Progress and verification
