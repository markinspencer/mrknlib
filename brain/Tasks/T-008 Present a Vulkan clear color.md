---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-006]
owner:
question:
reviewer:
---

## Outcome

The first native Vulkan frame reaches the SDL3 window.

## Scope

Create a Vulkan surface for the SDL3 window on Windows and select a device, queue and swapchain for presentation. Keep the first test to a clear and present.

## Acceptance checks

- [x] On Windows, inspect two frames with distinct requested clear colors. Save an image and identify the actual device and backend.
- [x] Exercise a device or surface initialization failure. Check that the error identifies the failed step and partial resources are released.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified the first Vulkan frames and surface recovery at 223ba49.

## Progress and verification

The [clear scenario](../../verification/scenarios/clear.md) presented two
400 by 240 frames on Windows x64 build 26200. The Vulkan device was an
NVIDIA GeForce RTX 2060 with driver 32.0.16.1088 and B8G8R8A8_UNORM.
The coordinator and reviewer inspected both captures. All 96,000 pixels
in each matched RGB (17, 83, 211) then (229, 121, 34). A separate
127 by 73 capture test caught one deliberately wrong pixel at (126, 72).

The failure fixture passed a null window after instance creation. SDL
reported a Vulkan surface creation failure and an invalid window. The
trace showed destruction of that instance before a successful retry
on the real window. Core, synchronization and object lifetime validation
reported no errors or warnings.

Reviewer review_surface found that f524426 could keep image records in
caller scratch storage. A separate probe confirmed that a reset reused
the same memory. The renderer now uses the default allocator. The corrected
worker build reused 32,768 bytes between frames and passed an additional
16 presentations. The capture and Vulkan branches ended at 1f66070
and 96d8fb1. Local evidence is in `verification/runs/T-008/capture/`
and `verification/runs/T-008/allocator/`.

Fresh reviewer review_clear passed the integrated revision
223ba4950707d5053aa4e490425cec1f9c43ba69, including 20 further
presentations over two window lifetimes with scratch resets. The input,
window, consumer and API privacy checks passed along with the board
and 15 tests. See `verification/runs/T-008/review/verdict.txt`.

Reviewer link_checks independently confirmed the basic consumer imports
neither graphics DLL. Window and input callers link with SDL3 alone.
The presentation fixture required the documented Vulkan import library.
See `verification/runs/T-008/linkage/verdict.txt`. This does not establish
window runtime support without the Vulkan loader. Size changes during
presentation are covered separately by T-010.
