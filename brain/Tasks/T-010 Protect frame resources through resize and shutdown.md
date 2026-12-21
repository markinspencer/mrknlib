---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-008]
owner: Frame lifetime worker
question:
reviewer:
---

## Outcome

Frames can repeat and presentation can recover from a changing window size.

## Scope

Track in-flight work, acquire and present outcomes, safe resource reuse, zero-sized surfaces and partial teardown. Keep the initial strategy simple.

## Acceptance checks

- [ ] Run repeated frame cycles while resizing, minimizing and restoring. Confirm that zero-sized surfaces suspend drawing and a visible frame returns.
- [ ] Close with work in flight and repeat startup. Check validation output for lifetime and synchronization faults and record unavailable diagnostics.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The frame worker owns Vulkan resource lifetime, resize handling and
library documentation on work/t010-frames in mrkn-r1-c. The fixture
worker owns the Windows cycle test and verification guide on
work/t010-checks in mrkn-r1-a. Both branches start at bfae9f0, the assignment
commit on product baseline 312c1e8.
Verify repeated presentations, zero-area suspension, actual images
after size changes, immediate shutdown and restart with synchronization
and lifetime validation active. Serialize desktop tests. The coordinator
integrates both branches for fresh review.

## Progress and verification

At bfae9f0, eight frames presented at 400 by 240. The first presentation
at 520 by 320 failed with VK_ERROR_OUT_OF_DATE_KHR. The minimized
window reported a drawing error at zero size. See the local traces in
`verification/runs/T-010/baseline/`.

The RTX 2060 supports both KHR and EXT swapchain maintenance1. Use
presentation fences to tell when it is safe to retire the old images
and semaphores. Report missing support during setup. A zero drawable
area skips the frame without an error. A closed window remains an error.

Reviewers review_frames and review_fences held candidate af39e05.
The frame checks passed, but a failure after acquiring an image could
reach shutdown before the acquisition signal completed. Device idle
does not cover that signal. No driver failure occurred. See the
[Khronos WSI discussion](https://github.com/KhronosGroup/Vulkan-Docs/issues/1059)
and `verification/runs/T-010/review/verdict.txt`.

Correction 196b23a restored the missing acquisition wait. Fresh reviewer
review_frame_final then held ddff1ce for the same ownership risk during
device loss. The reviewer simulated VK_ERROR_DEVICE_LOST immediately
after real submissions. In all three runs the graphics fence was still
pending when cleanup began. A diagnostic wait protected the resources.
A failed group wait followed by one lost status left two fences pending.
The driver stayed connected throughout. See the [lost device rules](https://docs.vulkan.org/spec/latest/chapters/devsandqueues.html#devsandqueues-lost-device)
and `verification/runs/T-010/review-final/loss/frames.log`.
