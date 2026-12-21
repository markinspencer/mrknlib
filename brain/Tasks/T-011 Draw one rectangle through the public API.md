---
status: Ready
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-009, T-010]
owner:
question:
reviewer:
---

## Outcome

A separate Jai caller can clear a frame and draw a colored rectangle without native graphics types.

## Scope

Implement the smallest public frame and rectangle calls. Define logical coordinates, color, clipping and draw order. Verify actual pixels.

## Acceptance checks

- [ ] Inspect a known-size image with an off-center rectangle. Check its interior color, background and edges against expected positions.
- [ ] Draw a partially clipped rectangle, an empty one and two overlapping rectangles. Confirm clipping, no stray pixels and last-submitted coverage.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
