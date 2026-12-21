---
status: In progress
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-016]
owner: Milestone two review
question:
reviewer:
---

## Outcome

A fresh consumer can apply the documented coordinate conventions consistently.

## Scope

Verify the conventions against actual screen output and the M1 example.

## Acceptance checks

- [ ] Independently compute one expected projected position. Compare the observed marker and inverse result after resizing and scaling.
- [ ] Run the original rectangle example with no camera. Confirm its coordinates and input behavior are unchanged.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The M2 reviewers use separate clean exports of this main assignment
above 47c5210. The Windows reviewer owns Vulkan, camera markers and the
original pointer example. The API reviewer checks conventions and an
external consumer. The third reviewer compares M1 behavior and audits
the combined evidence. Keep all three read-only. Local results belong
in verification/runs/T-017. Resolve findings before opening M3.

## Progress and verification
