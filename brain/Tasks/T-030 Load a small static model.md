---
status: Ready
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-029]
owner:
question:
reviewer:
---

## Outcome

A developer can load a documented static asset and display it using the mesh API.

## Scope

Support one bounded static format, initially a triangulated OBJ subset. Document accepted attributes and unsupported features. Leave skeletal animation and an asset editor out.

## Acceptance checks

- [ ] Use a small authored fixture. Compare its vertex and index data, bounds and rendered orientation against equivalent directly supplied geometry.
- [ ] Report malformed or unsupported faces with a useful diagnostic and release partial resources. Reload a valid model successfully.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
