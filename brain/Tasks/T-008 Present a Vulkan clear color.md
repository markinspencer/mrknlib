---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-006]
owner: Vulkan worker
question:
reviewer:
---

## Outcome

The first native Vulkan frame reaches the SDL3 window.

## Scope

Create a Vulkan surface for the SDL3 window on Windows and select a device, queue and swapchain for presentation. Keep the first test to a clear and present.

## Acceptance checks

- [ ] On Windows, inspect two frames with distinct requested clear colors. Save an image and identify the actual device and backend.
- [ ] Exercise a device or surface initialization failure. Check that the error identifies the failed step and partial resources are released.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The Vulkan worker owns the first private Vulkan renderer and its clear
fixture on work/t008-vulkan in mrkn-r1-c. Start from 0d7c88a. Coordinate
the desktop with T-007 and serialize any edits to the window module.
Verify two actual presented colors and a failed initialization.
A separate worker owns the client-area capture and pixel comparison
fixture on work/t008-capture in mrkn-r1-b from the same baseline.
The coordinator combines both branches before independent review.

## Progress and verification
