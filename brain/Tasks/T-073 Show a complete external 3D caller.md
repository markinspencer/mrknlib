---
status: Ready
priority: Normal
milestone: M13 Mesh drawing and release verification
depends_on: [T-071, T-072]
owner:
question:
reviewer:
---

## Outcome

Give a Jai developer a small runnable example that combines a model, many repeated objects, input and a measured overlay in a separate project.

## Scope

Include an external build recipe and a compact example with generated or redistributable assets. Keep the introductory pointer example separate. Document the optional steps for callers who need host events, lit meshes, sampling controls or direct resource management.

## Acceptance checks

- [ ] Follow the guide in a clean external directory. Build both renderers with the same Jai source. Verify lighting, texture orientation, depth, camera controls, repeated meshes, overlay and resizing. Record prerequisites, commands and actual captures.
- [ ] Compare the caller with T-057. Demonstrate the removal of copied build tools, backend string parsing, placeholder textures and CPU lighting groups. Include a worked conversion for handedness, winding, nonuniform scale and linear color. Preserve the caller's own loop and cleanup.
- [ ] Force a missing asset and a failed draw. Check the guide explains the observed diagnostic, recovery and retry. Have a fresh reader add a textured instance and change its filter using the guide alone. Verify the pointer quickstart still requires no 3D setup.
- [ ] Build on the M11 external project. Keep the timed update, named colors, fonts and image loaders usable beside the 3D scene. Verify a label after a rejected draw and a successful retry. Keep every asset independent of any game.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Model checks](../../verification/scenarios/model.md) · [Camera3 checks](../../verification/scenarios/camera3.md) · [Pointer checks](../../verification/scenarios/pointer.md)

## Human input

## Checkpoint

## Progress and verification
