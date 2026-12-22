---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-083]
owner:
question:
reviewer:
---

## Outcome

Display the actual renderer and drawable extent in a debug overlay without parsing `renderer_info()`.

## Scope

Make one typed query the source of renderer details. Distinguish the build choice from an active renderer. Derive a readable log from those values and keep last-frame statistics accessible. Document lifetimes.

## Acceptance checks

- [ ] Build the same overlay with each backend. Before the first swapchain and after shutdown, report absence unambiguously. With a live swapchain, compare backend, format, device name and pixel extent to native diagnostics.
- [ ] Resize, minimize, restore, fail initialization and retry. Verify values describe the actual swapchain and agree with the documented lifetime. Do not invent a device when none exists.
- [ ] Migrate overlays, logs and verification tools. Rename a display label in a disposable build. Backend selection and assertions must still use typed data. Confirm that querying the renderer neither creates a device nor forces GPU completion.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Renderers checks](../../verification/scenarios/renderers.md) · [Window checks](../../verification/scenarios/window.md)

## Human input

## Checkpoint

## Progress and verification
