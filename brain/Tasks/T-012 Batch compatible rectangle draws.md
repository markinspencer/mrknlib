---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-011]
owner: Rectangle batching worker
question:
reviewer:
---

## Outcome

A thousand compatible rectangles can share native draw commands without changing the image.

## Scope

Group adjacent compatible draws in submission order. Instrument native draw count separately from API calls. Handle capacity boundaries without dropping geometry.

## Acceptance checks

- [ ] Render 1 and 1,000 visible rectangles in a deterministic grid. Compare to the reference output and record submitted counts and actual native draw commands. Require fewer than 1,000 native draws for the large grid.
- [ ] Force at least one batch split with a small capacity. Check both sides of the split, including overlapping colors, against unbatched output.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The batching worker owns frame statistics, capacity, Vulkan commands
and API documentation in mrkn-r1-c on codex/t012-batching. The fixture
worker owns the reference and batched grids, split checks and verification
guide in mrkn-r1-a on codex/t012-grids. A separate verifier in mrkn-r1-b
on codex/t012-counts checks independent native counts and image equality.
Start from product baseline 68d2e28 and the assignment commit above it.
Use the desktop one worker at a time. Compare against the unbatched
reference and inspect the integrated build before advancing main.

## Progress and verification
