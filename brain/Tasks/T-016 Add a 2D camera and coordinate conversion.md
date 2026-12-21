---
status: In progress
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-015]
owner: 2D camera worker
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

In mrkn-r1-c the camera worker owns the module, guide, example and
root README on codex/t016-module. In mrkn-r1-a the marker worker owns
the fixture and instructions on codex/t016-markers. In mrkn-r1-b the
interaction worker verifies the example on codex/t016-interaction.
Start above 6f15979. Keep the original ticket order and parallelize
within this ticket. Use one desktop slot at a time.
Check both coordinate directions and pixel positions before and after a
resize, then independently review the merged Windows result.

## Progress and verification
