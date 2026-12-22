---
status: In progress
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-026]
owner: Milestone five review
question:
reviewer:
---

## Outcome

A reviewer can reproduce the supported text behavior and its limits.

## Scope

Check metrics, fallback, lifetime and source attribution from a clean checkout.

## Acceptance checks

- [ ] Build the example without system fonts. Verify documented font provenance, measured bounds and visible fallback glyphs.
- [ ] Draw text before and after a shader change and target switch. Check baseline, color and the surrounding sprites for regressions.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Review the combined M5 result on verified main 7329b48. Three
independent reviewers work in fresh exports under the local
`verification/runs/T-027/` folder. m5_scene owns the custom effect,
target and window scene. m5_layout checks source attribution, CPU
layout, callers and the captured pixels. m5_regress checks renderer
costs, lifetime and earlier scenes. Only one reviewer uses Vulkan
at a time, starting with m5_scene. Require written verdicts for the
same revision.

## Progress and verification
