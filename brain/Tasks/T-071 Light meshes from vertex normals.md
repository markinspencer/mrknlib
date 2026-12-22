---
status: Ready
priority: Normal
milestone: M13 Mesh drawing and release verification
depends_on: [T-070]
owner:
question:
reviewer:
---

## Outcome

Render an indexed model under a directional light without grouping triangles by their normals or updating each group's tint on the CPU.

## Scope

Add an opt-in lit path with caller-supplied normals, tint, ambient contribution and one directional light. Specify coordinate space, normal transformation, color encoding and material defaults. Let unlit callers supply positions and UVs without dummy normals. Keep unlit capacity and scalar, instanced and culled drawing available. Choose the layout that makes both paths clear. Leave general materials, asset import and scene management outside this task.

## Acceptance checks

- [ ] Use generated faces with known normals and a smooth surface. Check lit, unlit and back-facing samples against independent lighting calculations. Include camera motion, rotation, reflected winding and nonuniform scale. Define tolerances before comparing both backends.
- [ ] Render one material without CPU normal bins. Confirm draw count follows material and instance groups, independent of the number of normal directions. Compare scalar, instanced and culled output, including depth and a 2D overlay.
- [ ] Exercise malformed normal data, a degenerate transform and an invalid light. Define deterministic behavior with no partial upload or draw on rejection. Release while queued and after submission. Inspect validation and shutdown.
- [ ] Build the migrated unlit examples and OBJ loader. Match reference images and supported mesh sizes. Check bandwidth and frame times under T-056. Measure lit work separately. Show how to add normals to the same scene without regrouping its faces.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Mesh checks](../../verification/scenarios/mesh.md) · [Geometry checks](../../verification/scenarios/geometry.md) · [Instances checks](../../verification/scenarios/instances.md) · [Shaders checks](../../verification/scenarios/shaders.md)

## Human input

## Checkpoint

## Progress and verification
