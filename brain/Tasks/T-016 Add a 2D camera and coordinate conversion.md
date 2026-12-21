---
status: Ready
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-015]
owner:
question:
reviewer:
---

## Outcome

A developer can pan and zoom a scene and map pointer positions back to world coordinates.

## Scope

Provide forward and inverse conversion for a viewport. Keep controls out of the camera type.

## Acceptance checks

- [ ] Draw markers at known world positions and inspect them before and after a pan and zoom. Verify screen-to-world round trips at corners and center.
- [ ] Resize the viewport and check the pointer against the same markers. Document behavior for invalid zoom or empty viewports.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
