---
status: In progress
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-021]
owner: Scoped effect API worker
question:
reviewer:
---

## Outcome

A user can select a simple shader effect and pass parameters without native API objects.

## Scope

Define a small documented HLSL contract for textures, inputs and constants. Scope the effect and restore defaults. Defer arbitrary render passes and command recording.

## Acceptance checks

- [ ] Apply a tint only to the middle of three draws. Compare all three colors to expected values, including a changed parameter on the next frame.
- [ ] Reject an incompatible binding or missing shader with a useful error. Verify the default drawing path remains usable.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start at b14a3fe after the M3 review. In mrkn-r1-a the API worker
owns the public effect scope, caller, effect fixture and scene guides
on codex/t022-effects. In mrkn-r1-b the shader worker owns the HLSL
contract, build tools and shader guide on codex/t022-shaders. In
mrkn-r1-c the Vulkan worker owns private pipeline, parameter and
resource handling on codex/t022-renderer. First agree on bindings,
error behavior and batch keys. Compare the middle draw, a parameter
change and the default before and after rejection. Serialize GPU work
and review the integrated revision before closing.

## Progress and verification
