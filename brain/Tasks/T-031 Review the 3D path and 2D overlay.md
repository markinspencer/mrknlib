---
status: In progress
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-030]
owner: Independent 3D review
question:
reviewer:
---

## Outcome

A fresh reviewer can reproduce a model view with a text and sprite overlay.

## Scope

Check the public model example, coordinate conventions, depth and return to 2D drawing.

## Acceptance checks

- [ ] Compare expected and observed camera positions, winding, texture orientation and depth in a fixed view and a resized view.
- [ ] Reload the model and switch between 3D and 2D repeatedly. Check overlay state and resource retirement.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Review the full M6 range from M5 main 96e8580 through c44d59a on
the clean assignment commit. m6_scene owns the example, camera and
depth checks. m6_lifetime owns repeated reloads, transitions, resource
retirement and earlier regressions. m6_api owns independent data,
shader, projection and API checks. Use separate clean exports under
verification/runs/T-031. Serialize device work. Require all three
reviews and repeat affected checks after any correction.

## Progress and verification
