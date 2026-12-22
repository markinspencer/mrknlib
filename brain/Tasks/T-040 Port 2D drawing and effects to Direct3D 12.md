---
status: In progress
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-039]
owner: Direct3D 12 drawing team
question:
reviewer:
---

## Outcome

Existing 2D consumers work on either Windows backend through the same public API.

## Scope

Map geometry uploads, descriptors, shaders, textures, targets, fonts and draw batching to Direct3D 12. Preserve logical coordinates and color conventions.

## Acceptance checks

- [ ] Run M1 through M5 fixtures on both Windows backends. Compare positions, ordering, alpha, text, target orientation and native draw counts.
- [ ] Inspect a forced batch split and target resize under pending work. Require safe retirement, no validation defects and useful shader errors.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Begin on main d74b206. dx_draw owns drawing, DXIL pipelines
and frame integration in mrkn-r1-a on codex/t040-draw.
dx_images owns texture uploads, targets, readback and lifetime in
mrkn-r1-b on codex/t040-images. dx_2d_tests owns the public guide
and M1 through M5 checks in mrkn-r1-c on codex/t040-checks.
Serialize hardware use. Check actual output and native draws on
both renderers, including target resize during pending work and
shader failure recovery. Require fresh review of the combined
revision before starting the 3D port.

## Progress and verification
