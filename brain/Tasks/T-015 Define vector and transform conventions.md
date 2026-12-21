---
status: Ready
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-014]
owner:
question:
reviewer:
---

## Outcome

Callers can compose and invert 2D transforms predictably.

## Scope

Define minimal vector and matrix operations, units, handedness and multiplication order. Document tolerances and invalid inputs.

## Acceptance checks

- [ ] Check identity, translation and a known rotation with expected point values. Verify a noncommuting transform pair catches reversed multiplication.
- [ ] Round-trip points with an inverse within the stated tolerance. Verify that singular matrices produce the documented failure.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
