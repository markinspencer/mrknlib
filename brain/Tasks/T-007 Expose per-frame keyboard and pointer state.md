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

The caller can query keys, buttons and pointer position once per frame.

## Scope

Pump events in one place. Define pressed, held and released states, focus loss and pointer coordinates.

## Acceptance checks

- [ ] Hold and release a key across several updates. Observe exactly one press and one release, with held state in between.
- [ ] Click near all four corners before and after resizing. Verify positions in logical window units and confirm focus loss clears held inputs.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
