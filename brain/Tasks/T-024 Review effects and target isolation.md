---
status: In progress
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-023]
owner: Milestone four review
question:
reviewer:
---

## Outcome

A reviewer can verify custom drawing without state leaking to the next draw.

## Scope

Check a public consumer using an effect and a target. Keep backend-specific barriers and shader bindings private.

## Acceptance checks

- [ ] Inspect target output, the composed screen and the following default frame. Require the expected colors at all three stages.
- [ ] Run the invalid-binding and feedback cases with diagnostics. Verify subsequent drawing still passes M3 coverage.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Review verified main 9516aad against the M3 result b14a3fe. Three
independent reviewers use clean exports in verification/runs/T-024.
The scene reviewer checks a public custom shader consumer, target
bytes, composed window, default frame and rejection diagnostics.
The regression reviewer checks M3 after those failures and audits
native lifetime and earlier coverage. Serialize desktop use in that
order. The API reviewer checks the combined diff, clean build, prior
evidence, captures, regressions, cost and technical debt. Keep M5
closed pending review. No implementation changes in this assignment.

## Progress and verification
