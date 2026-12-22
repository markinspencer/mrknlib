---
status: Ready
priority: High
milestone: Conditional frame overlap
depends_on: [T-075]
owner:
question:
reviewer:
---

## Outcome

Let Vulkan prepare another frame while earlier graphics work completes, without showing stale objects or waiting for every previous frame.

## Scope

This work is outside Release 2. Start only after T-075, explicit follow-up authorization and a reproducible stall after T-060. Follow the [overlap decision](../Plans/Release-2.md#conditional-frame-overlap). T-084 reviews both paths.

Compare bounded one-slot and two-slot scheduling. Associate writable command, upload, depth and synchronization resources with safe reuse points. Track swapchain images and presentation completion separately from frame slots. Retire resources after all users finish.

## Acceptance checks

- [ ] Trace a sequence longer than both rings. Demonstrate overlap when supported, a bounded queue and no early reuse of acquire or present semaphores. Run Vulkan synchronization validation and inspect the recorded frames.
- [ ] Alternate distinctive geometry, targets, effects, text and instance data. Release and replace resources while queued and submitted. Verify frame order, immutable data, readback, depth and last-frame statistics after multiple wraps.
- [ ] Discard a new frame with an older submission pending. Exercise zero extent, resize, failed acquisition, interrupted submit or present, then retry and close with outstanding work. Verify clean recovery or the documented failure with no deadlock or premature destruction.
- [ ] Use T-056 to compare both depths under matched settings. Record time spent waiting for a slot, acquiring an image and presenting, plus p99 and queue depth. Choose the default by the release rule.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Frames checks](../../verification/scenarios/frames.md) · [Targets checks](../../verification/scenarios/targets.md) · [Geometry checks](../../verification/scenarios/geometry.md) · [Benchmark checks](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
