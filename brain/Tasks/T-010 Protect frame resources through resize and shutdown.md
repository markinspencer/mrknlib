---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-008]
owner:
question:
reviewer:
---

## Outcome

Frames can repeat and presentation can recover from a changing window size.

## Scope

Track in-flight work, acquire and present outcomes, safe resource reuse, zero-sized surfaces and partial teardown. Keep the initial strategy simple.

## Acceptance checks

- [x] Run repeated frame cycles while resizing, minimizing and restoring. Confirm that zero-sized surfaces suspend drawing and a visible frame returns.
- [x] Close with work in flight and repeat startup. Check validation output for lifetime and synchronization faults and record unavailable diagnostics.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified frame recovery and safe resource cleanup on Windows at 8fd298e.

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

The correction in 3fef9bf registers a fence for every operation that
can still be pending, including one reporting device loss. The renderer
waits on the full set before cleanup. An unresolved wait retains the
window for a later draw or close. Both retries passed. The fixture
worker added the [interrupted frame diagnostic](../../verification/scenarios/frames.md#check-an-interrupted-frame)
in 62ce64a. It exposed both earlier omissions and verified the fix.
Acquisition, submission and presentation had one, two and three
accepted fences respectively. All were covered before the safety wait.
Reviewer review_loss_logic independently confirmed the handles on 1a05a89.

A forced recording failure followed a real acquisition. The wait now
completed before destruction, and retry on the same window matched RGB
(99, 122, 45) at all 96,000 pixels. The diagnostic also recovered from
failure after submission. Device loss was simulated after accepted
operations. The driver stayed connected.

The [frame scenario](../../verification/scenarios/frames.md) presented
82 frames in two window lifetimes at 400 by 240, 520 by 320 and 360 by
200. All ten captures matched every pixel. Twelve skipped draws in
four minimized intervals produced no Vulkan calls. A separate diagnostic
at 1198 by 681 observed both graphics and presentation still pending
on entry to shutdown three times. The test avoids relying on that timing.

Two real stale-size presentations retried at the new size. Out-of-date
acquisition and suboptimal results were simulated separately. Vulkan
Profiles verified the EXT fallback and the missing-extension diagnostic.
The tested rendering path requires Vulkan 1.1 with KHR or EXT swapchain
maintenance and uses one frame in flight.

Fresh independent reviewer review_loss_run passed the combined revision
8fd298e3f032ccbade6726cd8611c277a1849938. Both holds are resolved.
The reviewer confirmed completion before the safety waits, a real wait
timeout followed by recovery, 42 matching images and clean validation.
Window, input, standalone consumer and failure checks passed, as did
the 50-note board and all 15 tests. The test host ran Windows x64 build
26200 at 100% scale on an RTX 2060 with driver 32.0.16.1088.

See `verification/runs/T-010/review-loss/` for the final verdict and
traces, `verification/runs/T-010/loss/` for the renderer diagnostics,
and `verification/runs/T-010/completion/coverage.txt` for the comparison.
