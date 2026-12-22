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

Choose smooth filtering for a receding 3D surface while keeping pixel art and text sharp in the same frame.

## Scope

Choose and explain a default for ordinary mesh draws. Let callers choose nearest or smoother sampling on a draw without mutating the texture. Support linear filtering and an opt-in mip chain for minified static textures. Document generation, edge handling, color space, storage cost and unsupported combinations.

## Acceptance checks

- [ ] Draw one high-contrast texture with nearest, linear and mip-filtered sampling in the same frame. Check known texel centers, halfway samples and a receding checkerboard at fixed camera positions on both renderers. Verify selected levels and compare tolerances chosen beforehand.
- [ ] Alternate samplers on one handle across consecutive frames. Inspect instanced and culled meshes plus a pixel-art sprite, atlas edge, target and text overlay. Check order, state isolation, documented defaults and grouping of compatible draws. Repeat across overlapping frames in [T-084](T-084%20Review%20bounded%20frame%20overlap.md) if that work starts.
- [ ] Try incomplete mip data, a non-power-of-two image, a one-pixel texture and a target without mip levels. Verify documented output or an actionable rejection with no partial draw. Recheck queued release, resize and restart.
- [ ] Record extra upload time, memory and draw cost separately for each opt-in mode. Compare explicit nearest sampling with the T-056 reference. Demonstrate creating a single-level texture without specifying mip options.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Mesh checks](../../verification/scenarios/mesh.md) · [Textures checks](../../verification/scenarios/textures.md) · [Sprites checks](../../verification/scenarios/sprites.md) · [Text checks](../../verification/scenarios/text.md)

## Human input

## Checkpoint

## Progress and verification
