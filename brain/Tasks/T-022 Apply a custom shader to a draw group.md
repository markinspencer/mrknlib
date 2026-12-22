---
status: Complete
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

- [x] Apply a tint only to the middle of three draws. Compare all three colors to expected values, including a changed parameter on the next frame.
- [x] Reject an incompatible binding or missing shader with a useful error. Verify the default drawing path remains usable.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The scoped effect API and HLSL build passed both reviews at df6f42b.

## Progress and verification

The [effect example](../../examples/effects.jai) wraps the middle disk
in `begin_effect` and `end_effect`. Each group copies four finite values.
Ending a frame with a scope open discards it and reports the missing
end. A rejected nested call leaves the active group intact.

The [shader build](../../shaders/README.md#custom-color-effect) selects one
trusted HLSL color function per build. Ordinary drawing needs only its
original four stages. Shaders for shapes and sprites share the function.
The renderer checks the two optional modules against the build's digest
file on first use. Keep the files together and restart after rebuilding.

The [frame checks](../../verification/scenarios/effects.md) compared every
pixel of the three rectangles. With tint, only the middle color changed
from RGB (240, 84, 24) to (60, 168, 96) on the next frame. Both sides
stayed (240, 168, 96). Swapping red and blue in HLSL before multiplying
produced (96, 84, 60) and (24, 168, 240). Checking that build against
the tint colors failed at (120, 0).

The native draw counts were 3, 3, 8, 6 and 2. The overlapping disk,
shapes and sprites looked identical with a limit of one and with
batching. Different parameters split batches. The last two ordinary
draws used the original texture and color.

The [shader checks](../../verification/scenarios/shaders.md) rejected
an extra texture at binding 7 and kept the four ordinary stages.
Missing, swapped and corrupted effect files returned diagnostics
before image acquisition. The following frame drew the default sprite
and rectangle in the same window with the original texture.

Independent reviewers passed `df6f42b555b141121bff2e2daf2b90fd68f46feb`.
Commands and evidence are under local `verification/runs/T-022/`.

- review_effect_gpu in `native/verdict.txt` also ran a channel rotation and
  a shader that distinguishes positive zero from negative zero. All four
  shaders passed. Queued release, immediate replacement, resize and
  restart passed. Validation found no warnings or errors in 84 Vulkan
  instances on the RTX 2060. The 22 earlier scene images and 23 camera
  replays matched byte for byte. Keys used targeted SDL events at 100%
  display scale. Fault probes simulated device and memory errors.
- review_effect_api in `api-review/verdict.txt` independently recomputed
  2,073,600 pixels in 40 native captures and checked the draw order.
  All ten invalid effects failed and recovered. The four ordinary
  shaders matched the baseline byte for byte. Clean consumers, privacy,
  existing public initializers, 115 links, the task checker and 15
  workspace tests passed.
