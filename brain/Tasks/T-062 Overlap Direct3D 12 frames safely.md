---
status: Ready
priority: High
milestone: M12 GPU memory and frame pacing
depends_on: [T-060]
owner:
question:
reviewer:
---

## Outcome

Let Direct3D 12 record a later frame while earlier work runs, without overwriting descriptors or upload data still in use.

## Scope

Compare one and two bounded frame slots. Use fence values to protect allocators, command recording, dynamic data, shader-visible descriptors, depth and resource retirement. Keep back-buffer selection distinct from frame completion.

## Acceptance checks

- [ ] Trace more frames than the slot and swapchain counts. Demonstrate bounded overlap and allocator reuse only after completion. Grow the descriptor set under load. Inspect alternating texture, mesh, text, target and overlay pixels for cross-frame corruption.
- [ ] Release and replace handles before and after submission. Discard a later frame during earlier GPU work. Check the correct frame's target bytes, depth and statistics. Exercise occlusion, resize, interrupted submit or fence wait, delayed shutdown and reopening with pending work.
- [ ] Inspect HRESULTs, device references, fence progress and debug output when available. Report unavailable diagnostics. No hang, early reuse, lost draw or unexpected live resource may pass.
- [ ] Use T-056 to compare both depths under matched settings. Record fence and presentation waits, p99 and queue depth. Choose the default by the release rule.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Renderers checks](../../verification/scenarios/renderers.md) · [Targets checks](../../verification/scenarios/targets.md) · [Geometry checks](../../verification/scenarios/geometry.md) · [Benchmark checks](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
