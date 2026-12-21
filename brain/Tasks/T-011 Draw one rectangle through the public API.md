---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-009, T-010]
owner: Vulkan rectangle worker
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

The Vulkan worker owns the graphics pipeline, shader loading and
vertex buffer in mrkn-r1-c on codex/t011-pipeline. The drawing worker
owns begin_frame, draw_rectangle, end_frame, clipping and module docs
in mrkn-r1-b on codex/t011-drawing. The fixture worker owns captured
image comparisons and the verification guide in mrkn-r1-a on
codex/t011-pixels. Start with product baseline 09950e5 and the assignment
commit above it. Combine the three parts in disposable exports for
native checks. Review the merged result before advancing main.

## Progress and verification
