---
status: Ready
priority: High
milestone: M12 External applications
depends_on: [T-063]
owner:
question:
reviewer:
---

## Outcome

Display the actual renderer and drawable extent in a debug overlay without parsing `renderer_info()`.

## Scope

Offer a small typed query for active backend and swapchain data. Distinguish the build choice from an active renderer. Retain `renderer_info()` as a readable description and `frame_stats()` for the last frame. Document value and string lifetimes.

## Acceptance checks

- [ ] Build the same overlay with each backend. Before the first swapchain and after shutdown, report absence unambiguously. With a live swapchain, compare backend, format, device name and pixel extent to native diagnostics.
- [ ] Resize, minimize, restore, fail initialization and retry. Verify values describe the actual swapchain and agree with the documented lifetime. Do not invent a device when none exists.
- [ ] Replace string prefix checks in the external demonstration. Run the unchanged Release 1 caller, including its string checks. Confirm the query neither creates a device nor forces GPU completion.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Renderers checks](../../verification/scenarios/renderers.md) · [Window checks](../../verification/scenarios/window.md)

## Human input

## Checkpoint

## Progress and verification
