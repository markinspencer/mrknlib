---
status: In progress
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-014]
owner: 2D transforms worker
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

The library worker owns modules/mrknlib and its README in mrkn-r1-c
on codex/t015-transform. The fixture worker owns the numerical scenario
and checks in mrkn-r1-a on codex/t015-fixture. An independent checker
challenges numerical boundaries and public imports in mrkn-r1-b
on codex/t015-boundaries. Start above 3b6b912. Verify the complete
consumer and failure paths before advancing main.

## Progress and verification
