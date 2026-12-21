---
status: Ready
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-038]
owner:
question:
reviewer:
---

## Outcome

A Windows caller can select Direct3D 12 explicitly and present frames.

## Scope

Add the native device, queues, swapchain, synchronization, lifetime management and DXIL build path. Keep Vulkan selectable on the same machine.

## Acceptance checks

- [ ] Confirm which backend actually ran. Inspect distinct clear colors, resize, minimize, restore and shutdown with diagnostics enabled where available.
- [ ] Exercise initialization failure. An explicit backend request must report failure rather than silently running a different backend. Verify Vulkan still starts.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
