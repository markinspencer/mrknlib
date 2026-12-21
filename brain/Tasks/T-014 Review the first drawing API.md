---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-013]
owner: Milestone one review
question:
reviewer:
---

## Outcome

A fresh reviewer can reproduce the public sample and the batching evidence.

## Scope

Review the complete first milestone using Vulkan on Windows. Record any gaps in rendered output or input behavior.

## Acceptance checks

- [ ] Rebuild the sample from its instructions. Compare pointer tracking and color changes with the documented behavior.
- [ ] Inspect the 1,000-rectangle image and native counts. Reject hidden dependencies on SDL3 or Vulkan in the consumer.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The Windows reviewer owns the clean sample build, interactive captures,
exit paths and batching trace. The architecture reviewer checks API
usability, ordering, resource ownership, performance evidence and debt.
A third reviewer audits the decision record and previous verification.
All reviews are read-only against the review assignment above 54440c0.
Use separate local proof folders under verification/runs/T-014. No
dependent work starts until the combined review passes.

## Progress and verification
