---
status: In progress
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-018]
owner: Vulkan sprite worker
question:
reviewer:
---

## Outcome

A caller can draw, scale, rotate and tint an image or a subregion.

## Scope

Support source rectangles, origin, sampling and alpha blending. Maintain painter order across texture changes.

## Acceptance checks

- [ ] Draw distinct atlas cells with nearest sampling. Inspect rotation and tint against a reference without neighboring texels bleeding in.
- [ ] Alternate textures while blending overlapping sprites. Compare to ordered single draws and verify compatible consecutive sprites batch.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start above ae9d77c after the verified texture checks at 8c05931.
The Vulkan worker owns the renderer, shaders and their build and
verification in mrkn-r1-c on codex/t019-renderer. The public API worker
owns the top-level module, example and guides in mrkn-r1-a on
codex/t019-sprites. The verification worker owns the independent
fixture and scenario in mrkn-r1-b on codex/t019-checks. Share exact
source hashes before testing together. Serialize desktop use. Check
actual Vulkan images and native draw counts, including a texture
released between a sprite call and the end of its frame.

## Progress and verification
