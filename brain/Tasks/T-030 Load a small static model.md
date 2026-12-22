---
status: In progress
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-029]
owner: Static model team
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

Start from verified T-029 main 5575389. obj_loader owns CPU loading,
ownership and the module guide in mrkn-r1-a on codex/t030-obj.
model_example owns the authored asset, example and root guide in
mrkn-r1-b on codex/t030-model-example. model_checks owns fixtures
and verification guides in mrkn-r1-c on codex/t030-model-checks.
Compare data, bounds and orientation to a direct mesh. Check malformed
faces, partial cleanup and reload. Serialize native tests. Review
the integrated result independently before advancing main.

## Progress and verification
