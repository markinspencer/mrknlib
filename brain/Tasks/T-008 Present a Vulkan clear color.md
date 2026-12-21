---
status: Ready
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-006]
owner:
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

## Progress and verification
