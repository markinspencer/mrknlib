---
status: Ready
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-021]
owner:
question:
reviewer:
---

## Outcome

A user can select a simple shader effect and pass parameters without native API objects.

## Scope

Define a small documented HLSL contract for textures, inputs and constants. Scope the effect and restore defaults. Defer arbitrary render passes and command recording.

## Acceptance checks

- [ ] Apply a tint only to the middle of three draws. Compare all three colors to expected values, including a changed parameter on the next frame.
- [ ] Reject an incompatible binding or missing shader with a useful error. Verify the default drawing path remains usable.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
