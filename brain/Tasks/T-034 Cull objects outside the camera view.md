---
status: In progress
priority: Normal
milestone: M7 Instancing and culling
depends_on: [T-033]
owner: Mesh visibility team
question:
reviewer:
---

## Outcome

The renderer can skip geometry known to be invisible without losing visible content.

## Scope

Use conservative bounds and a deterministic reference switch. Keep spatial simulation out of the library.

## Acceptance checks

- [ ] Compare culling on and off for a fixed camera path, including near-plane intersections and objects touching each frustum edge. Preserve visible pixels.
- [ ] Record fewer submitted instances for the sparse view and quantify overhead in the fully visible view using the M7 benchmark.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start from verified T-033 on main bb78635. visibility_api owns
the opt-in switch, conservative bounds and module guide on
codex/t034-visibility in mrkn-r1-a. visibility_scene owns camera
and edge checks in mrkn-r1-b on codex/t034-frustum. visibility_bench
owns matched measurements and guides on codex/t034-measure in
mrkn-r1-c. Keep comparison paths intact. Verify counts, captures,
boundary cases and CPU overhead. Serialize desktop work and timing,
then obtain independent reviews of the combined revision.

## Progress and verification
