---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-067]
owner:
question:
reviewer:
---

## Outcome

A misplaced overlay explains why it disappeared. A developer can move the draw to the correct scope without reading the renderer.

## Scope

Distinguish invalid drawing order from ordinary clipping for rectangles, lines, circles, sprites and text. Align diagnostics and recovery with T-066 and T-067. Avoid repeated boilerplate on valid draws. Preserve the image and existing statistics contract or verify the migration.

## Acceptance checks

- [ ] Draw a filled, opaque white 12 by 6 rectangle inside an active 3D view. Place it at whole pixel coordinates over black, with no clipping or transforms and one pixel per unit. Verify the image matches a reference without the rectangle and the diagnostic identifies the misplaced draw and the corrective action. Repeat with the other shape calls, a sprite and text.
- [ ] Move the rectangle after the view ends. Confirm exactly 72 pixels turn white in the requested area and the rest of the image stays unchanged on both renderers. A fully clipped valid shape must remain harmless.
- [ ] Try drawing outside a frame and after cancellation. Read the cause through the public interface and demonstrate recovery in the next valid frame. Repeat the ordering, clipping and batch checks.
- [ ] Give a fresh reader only the documented API and a failing overlay. Record whether they can correct it. Update the scope rules and corresponding example.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [3D camera](../../verification/scenarios/camera3.md) · [Shapes](../../verification/scenarios/shapes.md) · [Sprites](../../verification/scenarios/sprites.md)

## Human input

## Checkpoint

## Progress and verification
