---
status: Ready
priority: High
milestone: M13 Mesh drawing and release verification
depends_on: [T-063]
owner:
question:
reviewer:
---

## Outcome

Draw a solid or tinted mesh without creating, tracking and releasing a one-pixel white texture.

## Scope

Make a solid mesh the simplest draw. Let callers add a texture or tint without placeholder values or a different calling convention for scalar, instanced and culled draws. Keep texture validation and explicit ownership clear. Compare a private default with a dedicated untextured path. Choose the smallest option with equivalent output and no repeated allocation.

## Acceptance checks

- [ ] Compare the new form with an explicit opaque white texture on both backends. Check depths, tints, winding, equal-depth order, sparse culling and instance splits at 1,023, 1,024 and 1,025.
- [ ] Distinguish omission from supplying an invalid or released texture. Reject bad handles and invalid tint with no partial draw. Show the progression from a solid mesh to a textured instance group in the current examples.
- [ ] Exercise resize, renderer failure and restart across consecutive frames with one frame slot. Verify no per-frame texture upload, additional native draws or leaked resources. Show the removed caller lifecycle steps. Repeat with overlapping frames in [T-084](T-084%20Review%20bounded%20frame%20overlap.md) if that work starts.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Mesh checks](../../verification/scenarios/mesh.md) · [Instances checks](../../verification/scenarios/instances.md) · [Frustum checks](../../verification/scenarios/frustum.md)

## Human input

## Checkpoint

## Progress and verification
