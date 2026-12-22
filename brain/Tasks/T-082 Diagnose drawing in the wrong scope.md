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

- [ ] Move a 12 by 6 white crosshair into an active 3D view. Verify no crosshair pixels appear and the diagnostic identifies the misplaced draw and the corrective action. Repeat with the other shape calls, a sprite and text.
- [ ] Move the crosshair after the view ends. Confirm the expected 72 white pixels and unaffected scene on both renderers. A fully clipped valid shape must remain harmless.
- [ ] Try drawing outside a frame and after cancellation. Read the cause through the public interface and demonstrate recovery in the next valid frame. Repeat the ordering, clipping and batch checks.
- [ ] Give a fresh reader only the documented API and a failing overlay. Record whether they can correct it. Update the scope rules and corresponding example.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [3D camera](../../verification/scenarios/camera3.md) · [Shapes](../../verification/scenarios/shapes.md) · [Sprites](../../verification/scenarios/sprites.md)

## Human input

## Checkpoint

## Progress and verification
