---
status: Ready
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-013]
owner:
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

## Progress and verification
