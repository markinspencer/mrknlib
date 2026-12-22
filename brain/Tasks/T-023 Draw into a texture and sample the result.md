---
status: In progress
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-022]
owner: Render target API worker
question:
reviewer:
---

## Outcome

A caller can draw to an offscreen target and display it in the same frame.

## Scope

Provide a bounded target scope, restore the previous viewport and drawing state, and handle resource transitions internally.

## Acceptance checks

- [ ] Render asymmetric colored corners to a small target and sample it on screen. Check orientation, scale and unaffected draws after returning to the window.
- [ ] Reject reading the active output as an input. Resize and release the target while work is pending and verify clean recovery.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Start from verified main 1c24fd7. In mrkn-r1-a the API worker owns
the target scope, caller and guides on codex/t023-targets. In mrkn-r1-c
the renderer worker owns Vulkan resources, transitions and any required
shader changes on codex/t023-renderer. In mrkn-r1-b the test worker owns
the independent scene and verification guide on codex/t023-checks.
Agree on the target handle, viewport, scope and lifetime first.
Check the actual target and composed window, feedback, queued resize
and release. Rerun effect, texture, scope and frame regressions under
Vulkan validation. Serialize desktop access and review the exact merge.

## Progress and verification
