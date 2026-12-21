---
status: Ready
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-022]
owner:
question:
reviewer:
---

## Outcome

A caller can draw to an offscreen target and display it in the same frame.

## Scope

Provide a bounded target scope, restore the previous viewport and drawing state, and handle resource transitions internally.

## Acceptance checks

- [ ] Render asymmetric colored corners to a small target and sample it on screen. Check orientation, scale and unaffected draws after returning to the window.
- [ ] Reject reading the active output as an input. Resize and release the target while work is pending and verify clean recovery.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
