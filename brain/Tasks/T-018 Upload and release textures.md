---
status: In progress
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-017]
owner: Vulkan texture worker
question:
reviewer:
---

## Outcome

An application can create a texture from RGBA pixels and load a documented image format.

## Scope

Start with RGBA8 and one common format such as PNG. Define ownership, origin, row stride, filtering and safe release.

## Acceptance checks

- [ ] Use an asymmetric, odd-width image. Compare each corner to known pixel values after upload using a readback or diagnostic draw.
- [ ] Reject truncated input without leaks. Release a referenced texture, finish pending frames and verify stale handles cannot alias a new texture.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Begin M3 above 8bccf20 after M2 approval at 05a7bfa. The Vulkan
worker owns uploads, resource lifetime and readback in mrkn-r1-c
on codex/t018-gpu. The API worker owns the public module, file
loading, example and guides in mrkn-r1-a on codex/t018-api.
The verification worker owns fixture inputs, checks and scenario
in mrkn-r1-b on codex/t018-checks. Serialize Windows graphics runs.
Review the combined result before merging, including truncated data,
release during GPU use and stale handles after reuse.

## Progress and verification
